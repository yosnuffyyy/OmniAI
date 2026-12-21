import Foundation

struct ModelAsset: Sendable {
  let name: String
  let size: Int
  let hash: String
  let source: String
  var url: URL? { URL(string: "https://huggingface.co/" + source + "/" + name) }
}

extension LocalModel {
  var assets: [ModelAsset] {
    switch self {
    case .apple: return []
    case .story:
      let path = "karpathy/tinyllamas/resolve/0bd21da7698eaf29a0d7de3992de8a46ef624add/stories260K"
      return [
        ModelAsset(
          name: "stories260K.bin", size: 1_056_540,
          hash: "b0a507e7ad0f626624f17112325e66691f9076d622e1d3274d103d00299f2696", source: path),
        ModelAsset(
          name: "tok512.bin", size: 6227,
          hash: "037cb335abb25d1fa9e8ecae30ed2a3a8ace9302862ebcdc05d51a6bbb10c312", source: path),
      ]
    case .gguf:
      return [
        ModelAsset(
          name: "SmolLM2-135M-Instruct-Q8_0.gguf", size: 144_811_360,
          hash: "5a1395716f7913741cc51d98581b9b1228d80987a9f7d3664106742eb06bba83",
          source:
            "bartowski/SmolLM2-135M-Instruct-GGUF/resolve/09816acd5d99df7be770d85ea30822623dab342c")
      ]
    case .mlx:
      let path =
        "mlx-community/SmolLM2-135M-Instruct-8bit/resolve/0f0d9b8218915bc34d401e1a340b8c049d300d5e"
      return [
        ModelAsset(
          name: "model.safetensors", size: 143_030_401,
          hash: "ec569c771e56424636be99625aba9031abc525a68a5f4ab16d678eca96fef12c", source: path),
        ModelAsset(
          name: "tokenizer.json", size: 3_522_656,
          hash: "7d27c493c729a66ecefc837280b05d948b1ed50d130eebdbf911b1b36cf38ed7", source: path),
      ]
    }
  }
  var total: Int { assets.reduce(0) { $0 + $1.size } }
  var fileName: String {
    switch self {
    case .story: "story-v1.model"
    case .gguf: "smol-09816a.gguf"
    case .mlx: "smol-0f0d9b.model"
    case .apple: "system"
    }
  }
}
