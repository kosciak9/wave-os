{ fetchFromGitHub, runCommand }:
let
  rev = "ff8913ca900023b4b50b7d0db54fb9c321d7d29f";
  src = fetchFromGitHub {
    owner = "cloudflare";
    repo = "security-audit-skill";
    inherit rev;
    hash = "sha256-Q1M/AmIcco/0g8SUjOsh2ySOx/I0bWPSLvU85pMOVTY=";
  };
in
# Its scripts parse the skill's Markdown, so the files stay as upstream formats them.
runCommand "security-audit-skill-${builtins.substring 0 7 rev}" { } ''
  mkdir -p "$out"
  cp -R ${src}/skills/security-audit "$out/"
  chmod -R u+w "$out"
  cp ${src}/LICENSE "$out/security-audit/"
  # Audit runs go where the agent instructions put temporary work files, not into $HOME.
  substituteInPlace "$out/security-audit/SKILL.md" \
    --replace-fail 'defaulting to `~/security-audit-skill/<repo-name>/run-<N>`' \
      'defaulting to `security-audit/<repo-name>/run-<N>` in the directory your instructions give for temporary work files'
  # Only the user starts it: agents loaded it for ordinary code reviews.
  substituteInPlace "$out/security-audit/SKILL.md" \
    --replace-fail $'name: security-audit\ndescription:' \
      $'name: security-audit\ndisable-model-invocation: true\ndescription:'
''
