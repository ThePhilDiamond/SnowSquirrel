/// What to say when macOS doesn't do what the Open at login switch asked. Here, away from the call to macOS, so it
/// can be checked.
public enum LoginWords {
    /// `asked`: what the switch was set to. `on`: what macOS then reports. `waiting`: macOS holds it for the person's
    /// OK. `failed`: the call to macOS failed. Nil when it did as asked.
    public static func problem(asked: Bool, on: Bool, waiting: Bool, failed: Bool) -> String? {
        if asked && waiting { return "macOS is waiting for your OK. Turn Snow Squirrel on under Login Items." }
        if asked == on { return nil }
        return asked ? "macOS did not turn this on. If Snow Squirrel is listed under Login Items, remove it there, then try again."
                     : "macOS did not turn this off. Remove Snow Squirrel under Login Items."
    }
}
