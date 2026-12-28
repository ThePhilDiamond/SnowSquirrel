import SnowSquirrelAppKit

/// Snow Squirrel's starting point: the free build, with nothing added.
@main
enum Launcher {
    @MainActor static func main() {
        SnowSquirrelLaunch.run()
    }
}
