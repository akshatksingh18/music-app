import Foundation

/// Undo for a skip (Overcast's): Next on a song left midway offers to go back to it.
public enum SkipUndo {
    /// Offered for a song left at least 10 seconds in and more than 15 seconds before its end
    /// (an unknown length counts as midway); near either end a skip is meant.
    public static func offers(position: Double, duration: Double) -> Bool {
        position >= 10 && (duration <= 0 || duration - position > 15)
    }

    /// Where Undo goes back to: two seconds before the skip, so that moment is heard again.
    public static func resumePosition(_ position: Double) -> Double { Swift.max(0, position - 2) }
}
