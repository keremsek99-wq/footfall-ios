import SwiftUI

/// How Yorgan talks in the morning. Cheeky is the default and the onboarding voice;
/// the attitude changes only the lines he says during missions and in Lost and found.
enum Attitude: String, CaseIterable, Codable, Identifiable {
    case polite, cheeky, unhinged

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .polite: return "Polite"
        case .cheeky: return "Cheeky"
        case .unhinged: return "Unhinged"
        }
    }

    /// A sample of the voice, under the picker in Settings.
    var sample: LocalizedStringKey {
        switch self {
        case .polite: return "Have a lovely day. I'll be here."
        case .cheeky: return "I'll keep your spot warm. Forever."
        case .unhinged: return "YOU'LL BE BACK. THEY ALWAYS COME BACK."
        }
    }
}

/// Yorgan's lines that change with his attitude.
enum YorganLine {
    /// Walk mission, before 70 % of the steps.
    case walkEarly
    /// Walk mission, near the end.
    case walkLate
    case light
    case sums
    /// Lost and found, while the collection is not complete.
    case collection
    /// Yorgan's record (Insights), once there is a morning in it.
    case record

    func text(_ attitude: Attitude) -> LocalizedStringKey {
        switch (self, attitude) {
        case (.walkEarly, .polite): return "Oh, you're getting up? Take a blanket at least."
        case (.walkEarly, .cheeky): return "Nooo, come back. It's cold out there."
        case (.walkEarly, .unhinged): return "COME BACK. I WILL WAIT. I HAVE NOTHING BUT TIME."
        case (.walkLate, .polite): return "All right, all right. Have a lovely day."
        case (.walkLate, .cheeky): return "Not the door. Anything but the door!"
        case (.walkLate, .unhinged): return "NOT THE DOOR. I'M BEGGING YOU. NOT THE DOOR."
        case (.light, .polite): return "Ah, that's bright. Fair enough."
        case (.light, .cheeky): return "Aaargh! The light! Turn it off!"
        case (.light, .unhinged): return "MY EYES! WHO INVENTED LIGHT?!"
        case (.sums, .polite): return "Numbers already? You're very diligent."
        case (.sums, .cheeky): return "Numbers? At this hour? Rude."
        case (.sums, .unhinged): return "Math? At dawn? Who raised you?"
        case (.collection, .polite): return "You found that? I wondered where it went."
        case (.collection, .cheeky): return "Stop showing people this."
        case (.collection, .unhinged): return "Those were my things. MY THINGS."
        case (.record, .polite): return "You're getting good at this. I'm proud. Sort of."
        case (.record, .cheeky): return "Stop showing people this."
        case (.record, .unhinged): return "DELETE THIS. DELETE ALL OF THIS."
        }
    }
}

extension YorganLine {
    /// What Yorgan thinks of the mission being picked. One voice: these appear while setting up,
    /// before an attitude has been chosen.
    static func choice(_ kind: MissionKind) -> LocalizedStringKey {
        switch kind {
        case .steps: return "Walking? At this hour? Cruel."
        case .light: return "Not the light. Anything but the light."
        case .anchor: return "The kitchen? That's so far from me."
        case .photo: return "A photo of the sink? I'm not jealous."
        case .math: return "Sums? I'll stay right here, warm."
        }
    }

    /// Yorgan's mood for the same moment: the stricter the mission, the more worried he is.
    static func choiceMood(_ kind: MissionKind) -> Yorgan.Mood {
        switch kind {
        case .anchor, .photo: return .panic
        case .steps, .light: return .nervous
        case .math: return .smug
        }
    }
}
