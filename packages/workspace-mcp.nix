{
  lib,
  python313,
  fetchFromGitHub,
  writableTmpDirAsHomeHook,
  installShellFiles,
  llvmPackages_21,
}:
let
  # workspace-mcp 2.x needs FastMCP 4, which nixpkgs does not have yet;
  # the overrides are scoped to this package's interpreter.
  python = python313.override {
    self = python;
    packageOverrides = final: prev: {
      # MuPDF 1.28's binding generator, which PyMuPDF needs, finds no struct members with libclang 22
      # and newer: they resolve a type to its forward declaration. nixpkgs' recipe fits only those,
      # whose sources have a pyproject.toml.
      clang = (prev.clang.override { llvmPackages = llvmPackages_21; }).overridePythonAttrs {
        postPatch = ''
          cat > pyproject.toml <<'EOF'
          [build-system]
          requires = ["hatchling"]
          build-backend = "hatchling.build"
          [project]
          name = "clang"
          version = "${llvmPackages_21.libclang.version}"
          [tool.hatch.build.targets.wheel]
          packages = ["clang"]
          EOF
          echo 'Config.set_library_path("${lib.getLib llvmPackages_21.libclang}/lib")' >> clang/cindex.py
        '';
      };

      google-api-python-client = prev.google-api-python-client.overridePythonAttrs rec {
        version = "2.204.1";
        src = fetchFromGitHub {
          owner = "googleapis";
          repo = "google-api-python-client";
          tag = "v${version}";
          # The generated docs contain names differing only in case, so the
          # unpacked tree would hash differently on case-insensitive Darwin.
          postFetch = "rm -r $out/docs";
          hash = "sha256-sAEOI/RmaroIn1he+gDtKJpQps+pUCKqdD6GAjiVbks=";
        };
      };

      # FastMCP validates OpenAPI 3.1.2, supported since 0.6.
      openapi-pydantic = prev.openapi-pydantic.overridePythonAttrs rec {
        version = "0.6.0";
        src = fetchFromGitHub {
          owner = "mike-oakley";
          repo = "openapi-pydantic";
          tag = "v${version}";
          hash = "sha256-8vjZ2Sy5LY3h5PacLyUIga/xorGM27WmWxAHI6i7wUs=";
        };
        build-system = [ final.hatchling ];
      };

      fastmcp-slim = prev.fastmcp-slim.overridePythonAttrs (old: rec {
        # The implementation lives in fastmcp-slim, so it must match fastmcp below.
        version = "4.1.6";
        src = fetchFromGitHub {
          owner = "PrefectHQ";
          repo = "fastmcp";
          tag = "v${version}";
          hash = "sha256-FzJkoFfmbgS/XQn+5JjegcrqMF7jTy8Wnq6jHcrCZK8=";
        };
        # nixpkgs marks FastMCP 3 as incompatible with MCP 2; this package uses FastMCP 4.
        meta = old.meta // {
          broken = false;
        };
        patches = [ ];
        dependencies =
          with final;
          [
            mcp-types
            platformdirs
            pydantic
            pydantic-settings
            python-dotenv
            rich
            typing-extensions
          ]
          ++ pydantic.optional-dependencies.email;
        optional-dependencies =
          let
            keyValue = [
              final.py-key-value-aio
            ]
            ++ (with final.py-key-value-aio.optional-dependencies; filetree ++ keyring ++ memory);
            mcpClient = with final; [
              exceptiongroup
              httpx2
              mcp
              opentelemetry-api
              starlette
            ];
          in
          {
            mcp = mcpClient;
            anthropic = [ final.anthropic ];
            azure = with final; [
              azure-identity
              pyjwt
            ];
            client = [ final.authlib ] ++ mcpClient ++ keyValue;
            gemini = with final; [
              google-genai
              jsonref
            ];
            openai = [ final.openai ];
            server =
              with final;
              [
                authlib
                cyclopts
                griffelib
                joserfc
                jsonref
                jsonschema-path
                openapi-pydantic
                packaging
                pyperclip
                python-multipart
                pyyaml
                uncalled-for
                uvicorn
                watchfiles
                websockets
              ]
              ++ mcpClient
              ++ keyValue;
          };
      });

      fastmcp = prev.fastmcp.overridePythonAttrs (old: rec {
        version = "4.1.6";
        src = fetchFromGitHub {
          owner = "PrefectHQ";
          repo = "fastmcp";
          tag = "v${version}";
          hash = "sha256-FzJkoFfmbgS/XQn+5JjegcrqMF7jTy8Wnq6jHcrCZK8=";
        };
        patches = [ ];
        optional-dependencies = {
          inherit (final.fastmcp-slim.optional-dependencies)
            anthropic
            azure
            gemini
            openai
            ;
        };
        nativeCheckInputs =
          with final;
          [
            dirty-equals
            fastapi
            inline-snapshot
            opentelemetry-sdk
            psutil
            pytest-asyncio
            pytest-env
            pytest-examples
            pytest-httpx
            pytest-rerunfailures
            pytest-timeout
            pytest-xdist
            pytestCheckHook
            writableTmpDirAsHomeHook
            anthropic
            azure-identity
            google-genai
            openai
            # The tests import the tasks workspace package, which needs Docket.
            pydocket
          ]
          ++ inline-snapshot.optional-dependencies.dirty-equals;
        disabledTestPaths = old.disabledTestPaths ++ [
          # Needs the unpackaged prefab-ui.
          "tests/server/test_session_scope.py"
          # Code mode needs pydantic-monty 1.1, newer than nixpkgs has.
          "tests/experimental/transforms/test_code_mode.py"
        ];
        disabledTests = old.disabledTests ++ [
          # Needs the unpackaged prefab-ui.
          "TestPickerForm"
          # Code mode, as above.
          "test_code_mode_returns_task_tool_result"
          # FastMCP declares anthropic <2, whose MessageParam is a TypedDict; nixpkgs
          # ships 2.x where it is a Union, so the handler cannot build a message.
          # This package installs no anthropic extra, so the path is unused here.
          "test_handler_preserves_temperature_on_the_wire"
        ];
      });
    };
  };
  py = python.pkgs;
  dependencies = with py; [
    fastapi
    fastmcp
    google-api-python-client
    google-auth-httplib2
    google-auth-oauthlib
    httpx
    urllib3
    py-key-value-aio
    pyjwt
    python-dotenv
    pyyaml
    cryptography
    defusedxml
    email-validator
    pypdf
    pytz
    tzdata
    markdown-it-py
  ];
in
assert lib.versionAtLeast py.fastmcp.version "4.1.2";
assert lib.versionOlder py.fastmcp.version "5";
assert lib.versionAtLeast py.mcp.version "2.3.0";
assert lib.versionAtLeast py.pyasn1.version "0.6.4";
py.buildPythonApplication (finalAttrs: {
  pname = "workspace-mcp";
  version = "2.11.0";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "taylorwilsdon";
    repo = "google_workspace_mcp";
    tag = "v${finalAttrs.version}";
    hash = "sha256-FZdpr1g9A1KHdYp+P0se59Uo90VKUIgraJsFvVhSt1E=";
  };

  build-system = with py; [
    setuptools
    wheel
  ];

  nativeBuildInputs = [ installShellFiles ];
  postInstall = ''
    for command in workspace-mcp workspace-cli; do
      installShellCompletion --cmd "$command" --zsh \
        <(printf '#compdef %s\n_gnu_generic\n' "$command")
    done
  '';

  inherit dependencies;

  # Keep nixpkgs' shared dependencies until it catches up with upstream's security
  # floors; overriding them here would rebuild much of this interpreter.
  pythonRelaxDeps = [
    "urllib3"
  ];

  doCheck = true;

  nativeCheckInputs = with py; [
    # Legacy synchronous checks rely on pytest-asyncio restoring the current loop.
    pytest8_3CheckHook
    (pytest-asyncio_0.override { pytest = pytest_8_3; })
    google-cloud-storage
    httpx2
    opentelemetry-sdk
    opentelemetry-exporter-otlp
    requests
    writableTmpDirAsHomeHook
  ];

  pythonImportsCheck = [
    "core.server"
    "core.cli"
    "gmail.gmail_tools"
    "gcalendar.calendar_tools"
  ];

  __darwinAllowLocalNetworking = true;

  passthru = {
    inherit python;
    pythonEnvironment = python.withPackages (_: dependencies);
    pythonPath = "${finalAttrs.finalPackage}/${python.sitePackages}";
  };

  meta = {
    description = "Google Workspace MCP server and CLI";
    homepage = "https://github.com/taylorwilsdon/google_workspace_mcp";
    changelog = "https://github.com/taylorwilsdon/google_workspace_mcp/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "workspace-mcp";
  };
})
