import Foundation
import Testing

struct SearchTests {
    private let folder = URL(fileURLWithPath: "/tmp/Meeting", isDirectory: true)

    @Test func searchRanksNamesAndDistinguishesDuplicates() {
        var settings = MenuSettings()
        settings.templates = [
            FileTemplate(title: "Team Meeting", filename: "team.txt"),
            FileTemplate(title: "Meeting Notes", filename: "notes.md", pinned: true),
            FileTemplate(title: "Meeting", filename: "weekly.md"),
            FileTemplate(title: "Meeting", filename: "annual.txt"),
            FileTemplate(title: "Meeting", filename: "private.md", enabled: false)
        ]
        settings.addFavorites([folder])
        settings[.background].directCount = 0
        let actions = SearchAction.catalog(settings, for: nil) { _ in false }
        let results = SearchAction.matches("  mEEting ", in: actions)
        #expect(results.map(\.title) == ["Meeting", "Meeting", "Meeting", "Meeting Notes", "Team Meeting"])
        #expect(Set(results.map(\.id)).count == results.count)
        #expect(results[0].detail == "模板 · weekly.md")
        #expect(results[1].detail == "模板 · annual.txt")
        #expect(results[2].command == .visit(folder))
        #expect(SearchAction.matches("private", in: actions).isEmpty)
        #expect(SearchAction.matches("weekly.md", in: actions).first?.command == .create(settings.templates[2]))
        #expect(SearchAction.matches("  ", in: actions).map(\.id) == actions.map(\.id))
        #expect(actions.filter { $0.command == .copy(.path) }.count == 1)
    }

    @Test func searchUsesContextAndCanCreateNextToAFile() throws {
        var settings = MenuSettings()
        settings.applications = [LaunchApp(id: "markdown.app", name: "My Editor", extensions: "md"),
                                 LaunchApp(id: "image.app", name: "Viewer", extensions: "png"),
                                 LaunchApp(id: "toolbar.app", name: "Toolbar", visibility: .toolbarOnly)]
        settings.addFavorites([folder])
        settings[.file].hidden.insert(.favorites)
        let file = folder.appendingPathComponent("test.md", isDirectory: false)
        let selection = try #require(Selection(items: [file]))
        func results() -> [Command] { SearchAction.catalog(settings, for: selection) { _ in true }.map(\.command) }
        let commands = results()
        #expect(commands.contains(.open("markdown.app")))
        #expect(!commands.contains(.open("image.app")))
        #expect(!commands.contains(.open("toolbar.app")))
        #expect(!commands.contains(.visit(folder)))
        #expect(commands.contains(.create(settings.templates[1])))
        #expect(commands.contains(.clipboard))
        #expect(commands.contains(.note))
        #expect(selection.destination == folder)
        settings[.background].hidden.formUnion([.create, .clipboard])
        #expect(!results().contains(.create(settings.templates[0])))
        #expect(!results().contains(.clipboard))
        #expect(results().contains(.named(settings.templates)))
        #expect(settings.menu(for: nil) { _ in true }.isEmpty)
    }
}
