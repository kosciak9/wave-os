{
  buildNpmPackage,
  fetchFromGitHub,
}:

# Muse Code for opencode. The patch starts `muse serve` with a Location's first Muse session
# instead of with every Location, and closes it after 10 minutes without use: idle hosts kept
# polling Muse's session index, and nine of them held 2.9 of zilean's 4 cores. AV coordinators carry the same patch (av.coordinator in AV's
# infrastructure repository). To move to a new release, rebase the patch onto its tag.
buildNpmPackage (finalAttrs: {
  pname = "opencode-plugin-muse";
  version = "1.3.3";
  src = fetchFromGitHub {
    owner = "jondlorenzo";
    repo = "opencode-plugin-muse";
    tag = "v${finalAttrs.version}";
    hash = "sha256-++Eg3dgE1Lkw6rtscmKOpLcivXiEl+QEta2y7AS+NGU=";
  };
  patches = [ ./opencode-plugin-muse-lazy-start.patch ];
  npmDepsHash = "sha256-QN12yDnBuVRb7lV5bb5ZQwsbt48MRPvHnzdc9ERQUoE=";
})
