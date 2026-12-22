import Foundation
import Combine

@MainActor
final class TableSelectionViewModel: ObservableObject {

    @Published var floors: [DiningFloor] = []
    @Published var tables: [DiningTable] = []
    @Published var orderTotalsByTableId: [Int: Double] = [:]
    @Published var customersByTableId: [Int: String] = [:]
    @Published var selectedFloorId: Int?
    @Published var selectedTableId: Int?
    @Published var isLoading = false
    @Published var isUpdatingStatus = false
    @Published var savingLayout = false
    @Published var layoutEditMode = false
    @Published var merging = false
    @Published var mergeGroups: [TableMergeGroup] = []
    @Published var error: String?

    private let tableRepository: TableRepository
    private let orderRepository: OrderRepository
    private let storeIdProvider: () -> Int

    init(tableRepository: TableRepository,
         orderRepository: OrderRepository,
         storeIdProvider: @escaping () -> Int = { TokenManager.storeId }) {
        self.tableRepository = tableRepository
        self.orderRepository = orderRepository
        self.storeIdProvider = storeIdProvider
    }

    var selectedTable: DiningTable? {
        guard let selectedTableId else { return nil }
        return tables.first { $0.id == selectedTableId }
    }

    var selectedCustomerName: String {
        guard let selectedTableId else { return "" }
        return customersByTableId[selectedTableId] ?? ""
    }

    var selectedFloor: DiningFloor? {
        guard let selectedFloorId else { return nil }
        return floors.first { $0.id == selectedFloorId }
    }

    var visibleTables: [DiningTable] {
        guard let floor = selectedFloor else { return [] }
        return tables.filter { $0.belongs(to: floor) }
    }

    func groupFor(tableId: Int) -> TableMergeGroup? {
        let key = String(tableId)
        return mergeGroups.first { group in
            group.masterTableNumberValue == key || group.memberTableNumbersValue.contains(key)
        }
    }

    func isMergedMember(_ tableId: Int) -> Bool {
        groupFor(tableId: tableId)?.memberTableNumbersValue.contains(String(tableId)) == true
    }

    func masterTableId(_ tableId: Int) -> Int {
        Int(groupFor(tableId: tableId)?.masterTableNumberValue ?? "") ?? tableId
    }

    func masterTable(for table: DiningTable) -> DiningTable {
        let id = masterTableId(table.id)
        return tables.first { $0.id == id } ?? table
    }

    func mergeSummary(for tableId: Int) -> String? {
        guard let group = groupFor(tableId: tableId),
              !group.memberTableNumbersValue.isEmpty else { return nil }
        let ids = [group.masterTableNumberValue] + group.memberTableNumbersValue
        let names = ids.map { id -> String in
            if let table = tables.first(where: { String($0.id) == id }), !table.nameValue.isEmpty {
                return table.nameValue
            }
            return "#\(id)"
        }
        return names.joined(separator: " + ")
    }

    func mergeLabel(for table: DiningTable) -> String? {
        guard let group = groupFor(tableId: table.id),
              !group.memberTableNumbersValue.isEmpty else { return nil }
        let key = String(table.id)
        if group.memberTableNumbersValue.contains(key) {
            let masterName = tables.first { String($0.id) == group.masterTableNumberValue }?.nameValue ?? ""
            let name = masterName.isEmpty ? group.masterTableNumberValue : masterName
            return L10n.t("Merged into %@", name)
        }
        return L10n.t("Merged (%lld)", group.memberTableNumbersValue.count + 1)
    }

    func refresh() async {
        guard !isLoading else { return }
        let storeId = storeIdProvider()
        guard storeId > 0 else {
            error = L10n.t("Store not found")
            return
        }
        isLoading = true
        error = nil
        defer { isLoading = false }

        do {
            let floors = try await tableRepository.floors(storeId: storeId)
            let tables = try await tableRepository.tables(storeId: storeId)
            let totals = await loadTotals(for: tables)
            let groups = (try? await orderRepository.mergeGroups()) ?? mergeGroups
            self.floors = floors
            self.tables = tables
            self.orderTotalsByTableId = totals
            self.mergeGroups = groups

            if selectedFloorId == nil || !floors.contains(where: { $0.id == selectedFloorId }) {
                selectedFloorId = floors.first?.id
            }
            let floor = self.floors.first { $0.id == selectedFloorId }
            if let selectedTableId,
               let table = tables.first(where: { $0.id == selectedTableId }),
               let floor, table.belongs(to: floor) {
                self.selectedTableId = selectedTableId
            } else {
                self.selectedTableId = nil
            }
        } catch {
            self.error = ApiErrorPresenter.message(for: error, httpFormat: "Failed to load tables: HTTP %d")
        }
    }

    func selectFloor(_ floorId: Int) {
        selectedFloorId = floorId
        if let table = selectedTable, let floor = floors.first(where: { $0.id == floorId }),
           table.belongs(to: floor) {
            return
        }
        selectedTableId = nil
    }

    func selectTable(_ tableId: Int) {
        selectedTableId = tableId
        Task { await refreshTableTotal(tableId) }
    }

    func setCustomer(_ name: String) {
        guard let selectedTableId else { return }
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty {
            customersByTableId.removeValue(forKey: selectedTableId)
        } else {
            customersByTableId[selectedTableId] = value
        }
    }

    @discardableResult
    func seatTable(_ tableId: Int, guestCount: Int? = nil) async -> Bool {
        await updateStatus(tableId: tableId, status: DiningTable.statusOccupied,
                           guestCount: guestCount)
    }

    @discardableResult
    func markBillRequested(_ tableId: Int) async -> Bool {
        await updateStatus(tableId: tableId, status: DiningTable.statusBillRequested)
    }

    @discardableResult
    func clearTable(_ tableId: Int) async -> Bool {
        await updateStatus(tableId: tableId, status: DiningTable.statusAvailable)
    }

    @discardableResult
    func checkoutReservation(_ tableId: Int, reason: String? = nil) async -> Bool {
        await updateStatus(tableId: tableId, status: DiningTable.statusOccupied,
                           reason: reason)
    }

    // MARK: - Merge

    func mergeTables(sourceTableId: Int, targetTableId: Int) async {
        guard sourceTableId != targetTableId, !merging else { return }
        guard let source = tables.first(where: { $0.id == sourceTableId }),
              let target = tables.first(where: { $0.id == targetTableId }) else { return }
        merging = true
        error = nil
        defer { merging = false }
        do {
            _ = try await orderRepository.mergeTables(
                sourceTableNumber: String(sourceTableId),
                targetTableNumber: String(targetTableId))
            let guests = source.guestCountValue + target.guestCountValue
            let status = target.statusValue.isEmpty ? DiningTable.statusOccupied : target.statusValue
            _ = try? await tableRepository.updateTableStatus(
                id: targetTableId, status: status,
                guestCount: guests > 0 ? guests : nil, reason: nil)
            selectedTableId = targetTableId
            await refresh()
        } catch {
            self.error = ApiErrorPresenter.message(for: error)
        }
    }

    func unmergeTable(_ tableId: Int) async {
        guard !merging else { return }
        merging = true
        error = nil
        defer { merging = false }
        do {
            _ = try await orderRepository.unmergeTable(tableNumber: String(tableId))
            await refresh()
        } catch {
            self.error = ApiErrorPresenter.message(for: error)
        }
    }

    // MARK: - Layout

    func setLayoutEditMode(_ enabled: Bool) {
        layoutEditMode = enabled
        if enabled { error = nil }
    }

    func moveTable(_ tableId: Int, posX: Int, posY: Int) {
        guard let index = tables.firstIndex(where: { $0.id == tableId }) else { return }
        let width = layoutWidth(tables[index])
        let height = layoutHeight(tables[index])
        let clampedX = min(max(0, posX), max(0, 100 - width))
        let clampedY = min(max(0, posY), max(0, 100 - height))
        tables[index].posX = clampedX
        tables[index].posY = clampedY
    }

    func resizeTable(_ tableId: Int, width: Int, height: Int) {
        guard let index = tables.firstIndex(where: { $0.id == tableId }) else { return }
        let x = layoutX(tables[index])
        let y = layoutY(tables[index])
        tables[index].width = min(max(5, width), max(5, 100 - x))
        tables[index].height = min(max(5, height), max(5, 100 - y))
    }

    func saveTableLayout(_ tableId: Int) async {
        guard let table = tables.first(where: { $0.id == tableId }), !savingLayout else { return }
        let request = TableLayoutRequest(id: table.id,
                                        posX: layoutX(table),
                                        posY: layoutY(table),
                                        width: layoutWidth(table),
                                        height: layoutHeight(table))
        savingLayout = true
        error = nil
        defer { savingLayout = false }
        do {
            try await tableRepository.updateTableLayouts([request])
        } catch {
            self.error = ApiErrorPresenter.message(for: error)
        }
    }

    private func layoutX(_ table: DiningTable) -> Int { min(max(0, table.posX ?? 10), 95) }
    private func layoutY(_ table: DiningTable) -> Int { min(max(0, table.posY ?? 10), 95) }
    private func layoutWidth(_ table: DiningTable) -> Int { min(max(5, table.width ?? 12), 100) }
    private func layoutHeight(_ table: DiningTable) -> Int { min(max(5, table.height ?? 12), 100) }

    @discardableResult
    private func updateStatus(tableId: Int, status: String,
                              guestCount: Int? = nil, reason: String? = nil) async -> Bool {
        guard !isUpdatingStatus else { return false }
        isUpdatingStatus = true
        error = nil
        defer { isUpdatingStatus = false }
        do {
            let updated = try await tableRepository.updateTableStatus(
                id: tableId, status: status, guestCount: guestCount, reason: reason)
            if let index = tables.firstIndex(where: { $0.id == updated.id }) {
                tables[index] = updated
            }
            if updated.isAvailable {
                customersByTableId.removeValue(forKey: updated.id)
            }
            return true
        } catch {
            self.error = ApiErrorPresenter.message(for: error)
            return false
        }
    }

    private func loadTotals(for tables: [DiningTable]) async -> [Int: Double] {
        await withTaskGroup(of: (Int, Double).self) { group in
            for table in tables {
                group.addTask { [orderRepository] in
                    let number = String(table.id)
                    let total = (try? await orderRepository.tableOrders(tableNumber: number))?
                        .runningTotalValue ?? table.runningTotalValue
                    return (table.id, total)
                }
            }
            var totals: [Int: Double] = [:]
            for await (id, total) in group {
                totals[id] = total
            }
            return totals
        }
    }

    private func refreshTableTotal(_ tableId: Int) async {
        let response = try? await orderRepository.tableOrders(tableNumber: String(tableId))
        guard let response, selectedTableId == tableId else { return }
        orderTotalsByTableId[tableId] = response.runningTotalValue
    }
}
