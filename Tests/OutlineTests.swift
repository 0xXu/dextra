import Foundation
import Testing

struct OutlineTests {
    private func index(_ row: OutlineRow.ID, _ settings: MenuSettings, _ context: Context = .background) -> Int {
        settings.outline(context) { _ in true }.firstIndex { $0.id == row }!
    }

    @Test func foldSeparatesTheRealFirstLevel() {
        for context in Context.allCases {
            let settings = MenuSettings()
            let rows = settings.outline(context) { _ in true }
            let fold = rows.firstIndex(of: .fold)!
            let direct = rows[..<fold].compactMap { if case .entry(let entry, _) = $0 { entry } else { nil } }
            let menu = settings.menu(for: context.sample) { _ in true }
            #expect(direct == Array(menu.dropLast()))
            #expect(menu.last?.id == .overflow)
        }
    }

    @Test func movingAcrossTheFoldChangesItsCount() throws {
        var settings = MenuSettings()
        // create, terminal, path | open, formats, (favorites idle), clipboard, named; name hidden
        settings.moveRow(from: index(.action(.formats), settings), to: 0, in: .background) { _ in true }
        #expect(settings[.background].directCount == 4)
        #expect(settings[.background].order.first == .formats)
        settings.moveRow(from: index(.action(.formats), settings), to: index(.fold, settings) + 1, in: .background) { _ in true }
        #expect(settings[.background].directCount == 3)
        settings.moveRow(from: index(.fold, settings), to: 1, in: .background) { _ in true }
        #expect(settings[.background].directCount == 1)
        settings.moveRow(from: index(.fold, settings), to: 99, in: .background) { _ in true }
        #expect(settings[.background].directCount == 1)
        let end = settings.outline(.background) { _ in true }.count
        settings.moveRow(from: index(.fold, settings), to: end, in: .background) { _ in true }
        #expect(settings[.background].directCount == 99)
        #expect(settings[.background].hidden == [.name])
        #expect(throws: Never.self) { try MenuStore.encoded(settings) }
    }

    @Test func pinnedTemplatesTravelWithCreate() {
        var settings = MenuSettings()
        settings.templates[2].pinned = true
        settings[.background].directCount = 1
        #expect(settings.outline(.background) { _ in true }[1] == .fold)
        settings.moveRow(from: 0, to: index(.action(.path), settings), in: .background) { _ in true }
        #expect(settings[.background].order.prefix(3) == [.terminal, .create, .path])
        #expect(Set(settings[.background].order) == Set(Context.background.actions))
    }

    @Test func hidingKeepsNeighboursAndPlace() {
        var settings = MenuSettings()
        let original = settings[.background]
        settings.setHidden(true, .terminal, in: .background) { _ in true }
        #expect(settings[.background].directCount == 2)
        settings.setHidden(false, .terminal, in: .background) { _ in true }
        #expect(settings[.background] == original)
        settings.setHidden(true, .formats, in: .background) { _ in true }
        #expect(settings[.background].directCount == 3)
        // Dragging out of and into the tray also toggles an action.
        settings.moveRow(from: index(.action(.name), settings), to: 0, in: .background) { _ in true }
        #expect(!settings[.background].hidden.contains(.name))
        #expect(settings[.background].order.first == .name)
        #expect(settings[.background].directCount == 4)
        let end = settings.outline(.background) { _ in true }.count
        settings.moveRow(from: 0, to: end, in: .background) { _ in true }
        #expect(settings[.background].hidden == [.name, .formats])
        #expect(settings[.background].directCount == 3)
    }
}
