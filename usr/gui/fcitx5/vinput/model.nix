{ pkgs }: let
  modelId = "model.sherpa-onnx.x-asr-960ms-streaming-zipformer-transducer-zh-en-punct-int8";
  pins = import <npins> { input = ./sources.json; };
  registry = pkgs.lib.importJSON "${pins.vinput-registry}/registry/models.json";
  model = pkgs.lib.findSingle (item: item.id == modelId)
    (throw "Missing Vinput model: ${modelId}")
    (throw "Duplicate Vinput model: ${modelId}")
    registry.items;
  archive = pkgs.fetchurl { inherit (model) urls sha256; };
in pkgs.runCommand "vinput-${modelId}" {
  nativeBuildInputs = [ pkgs.gnutar pkgs.bzip2 pkgs.sentencepiece ];
  manifest = assert builtins.isAttrs model.vinput_model; builtins.toJSON model.vinput_model;
  passthru = { inherit modelId; };
} ''
  mkdir -p $out
  tar -xf ${archive} --strip-components=1 -C $out
  # Vinput expects this vocabulary, but the archive only includes the SentencePiece model.
  spm_export_vocab --model=$out/bpe.model --output_format=vocab > $out/bpe.vocab
  printf '%s\n' "$manifest" > $out/vinput-model.json
''
