{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  pkg-config,
  shaderc,
  spirv-headers,
  vulkan-headers,
  vulkan-loader,
}:

# Only the CLI, which is also the OpenAI-compatible HTTP server (`crispasr --server`), with the
# Vulkan backend for zilean's GPU.
stdenv.mkDerivation (finalAttrs: {
  pname = "crispasr";
  version = "0.8.57";

  src = fetchFromGitHub {
    owner = "CrispStrobe";
    repo = "CrispASR";
    tag = "v${finalAttrs.version}";
    fetchSubmodules = true;
    hash = "sha256-oLoODrYX80yViPujVvO5YZ5iKJaBG/ZHIRChHhwAEKA=";
  };

  nativeBuildInputs = [
    cmake
    pkg-config
    shaderc
  ];
  buildInputs = [
    spirv-headers
    vulkan-headers
    vulkan-loader
  ];

  cmakeFlags = [
    (lib.cmakeBool "BUILD_SHARED_LIBS" false)
    (lib.cmakeBool "GGML_VULKAN" true)
    (lib.cmakeBool "CRISPASR_BUILD_TESTS" false)
    # Without -march=native ggml builds for plain x86-64; zilean's Haswell has these, and they
    # speed up what stays on the CPU (audio front end, ops Vulkan lacks).
    (lib.cmakeBool "GGML_NATIVE" false)
    (lib.cmakeBool "GGML_SSE42" true)
    (lib.cmakeBool "GGML_AVX" true)
    (lib.cmakeBool "GGML_AVX2" true)
    (lib.cmakeBool "GGML_BMI2" true)
    (lib.cmakeBool "GGML_FMA" true)
    (lib.cmakeBool "GGML_F16C" true)
  ];

  buildPhase = ''
    runHook preBuild
    cmake --build . --target crispasr-cli -j "$NIX_BUILD_CORES"
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 bin/crispasr "$out/bin/crispasr"
    runHook postInstall
  '';

  meta = {
    description = "Speech recognition engine for many open ASR models, built on ggml";
    homepage = "https://github.com/CrispStrobe/CrispASR";
    license = lib.licenses.mit;
    mainProgram = "crispasr";
    platforms = lib.platforms.linux;
  };
})
