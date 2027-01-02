// libgtavai.dylib: asks the iPhone's own language model (Apple Intelligence; on the phone, no account, no network).
// Loaded by the GTA app when present (touch_controls: AI button). Exactly one call of `done`: (answer, nil) or (nil, why not).
import Foundation
import FoundationModels

public typealias Done = @convention(c) (UInt32, UnsafePointer<CChar>?, UnsafePointer<CChar>?) -> Void

@_cdecl("gtav_ai_ask")
public func gtavAIAsk(_ id: UInt32, _ request: UnsafePointer<CChar>, _ rules: UnsafePointer<CChar>, _ done: @escaping Done) {
  let text = String(cString: request), instructions = String(cString: rules)
  func fail(_ why: String) { why.withCString { done(id, nil, $0) } }
  guard #available(iOS 26.0, *) else { return fail("needs iOS 26") }
  Task.detached {
    // Permissive: a game's "rocket launcher" and "enemies" are not refused. (Plain text answers only.)
    let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
    if case .unavailable(let why) = model.availability {
      "\(why)".withCString { done(id, nil, $0) }
      return
    }
    do {
      let session = LanguageModelSession(model: model, instructions: instructions)
      let answer = try await session.respond(to: text, options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 160))
      answer.content.withCString { done(id, $0, nil) }
    } catch {
      "\(error)".withCString { done(id, nil, $0) }
    }
  }
}
