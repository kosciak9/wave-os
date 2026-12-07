{
  stdenvNoCC,
  fetchurl,
  lib,
}:

stdenvNoCC.mkDerivation {
  pname = "cohere-transcribe-model";
  version = "2.0";

  # Cohere Transcribe 2 (2B), quantized to q5_0 for CrispASR.
  src = fetchurl {
    url = "https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF/resolve/2965d8452a2b9f951439f66bc287ec469a4118af/cohere-transcribe-2-q5_0.gguf";
    hash = "sha256-jS2Z5+JWR6uiLySr7VYc8+/7DIaW2Hi9gcsko1yLPS0=";
  };

  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    install -Dm644 "$src" "$out/share/cohere-transcribe/cohere-transcribe-2-q5_0.gguf"
    runHook postInstall
  '';

  meta = {
    description = "Cohere Transcribe 2 speech recognition model in GGUF for CrispASR";
    homepage = "https://huggingface.co/CohereLabs/cohere-transcribe-2.0";
    license = lib.licenses.asl20;
    platforms = lib.platforms.all;
  };
}
