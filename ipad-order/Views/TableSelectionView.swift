import SwiftUI

struct TableSelectionView: View {
    @ObservedObject var viewModel: TableSelectionViewModel
    let onAddOrder: (DiningTable) -> Void
    let onViewOrder: (DiningTable) -> Void

    @EnvironmentObject var session: AppSession
    @Environment(\.dependencies) private var dependencies

    @State private var showSettings = false
    @State private var showCustomerPicker = false
    @State private var showSeatDialog = false
    @State private var pendingSeatThenAdd = false
    @State private var guestCountText = ""
    @State private var showClearConfirm = false
    @State private var mergeSourceId: Int?
    @State private var unmergeTargetId: Int?

    var body: some View {
        VStack(spacing: 0) {
            topBar
            floorBar
            if let error = viewModel.error, !error.isEmpty {
                errorBanner(error)
            }
            HStack(alignment: .top, spacing: 12) {
                floorPlanPane
                selectedPane
                    .frame(width: 340)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.posBgLight)
        }
        .background(Color.posBgLight)
        .task { await viewModel.refresh() }
        .overlay {
            if showCustomerPicker {
                Color.black.opacity(0.4).ignoresSafeArea()
                    .onTapGesture { showCustomerPicker = false }
                CustomerPickerPopup(
                    linkedCustomer: nil,
                    customerRepository: dependencies.customerRepository,
                    onSelect: { customer in
                        viewModel.setCustomer(customer.displayName)
                        showCustomerPicker = false
                    },
                    onClear: {
                        viewModel.setCustomer("")
                        showCustomerPicker = false
                    },
                    onClose: { showCustomerPicker = false }
                )
                .environment(\.dependencies, dependencies)
            }
            if showSeatDialog, let table = viewModel.selectedTable {
                seatDialog(table)
            }
            if let sourceId = mergeSourceId {
                mergeTargetDialog(sourceId: sourceId)
            }
            if let targetId = unmergeTargetId, let table = viewModel.tables.first(where: { $0.id == targetId }) {
                unmergeDialog(table: table)
            }
        }
        .alert(isPresented: $showClearConfirm) {
            Alert(title: Text("Clear table"),
                  message: Text(L10n.t("Clear %@ (make available)?", viewModel.selectedTable?.nameValue ?? "")),
                  primaryButton: .destructive(Text("Clear")) {
                      if let table = viewModel.selectedTable {
                          Task { _ = await viewModel.clearTable(table.id) }
                      }
                  },
                  secondaryButton: .cancel())
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(container: dependencies)
                .environmentObject(session)
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "tablecells.fill")
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(.white)
            Text("Table Order")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.white)
            Spacer()
            Text(L10n.t("Cashier: %@", session.username))
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.85))
            Button {
                Task { await viewModel.refresh() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .bold))
                    Text("Refresh").font(.system(size: 13, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 12).frame(height: 36)
                .background(Color.white.opacity(0.16))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isLoading)
            if viewModel.savingLayout {
                ProgressView().scaleEffect(0.7).tint(.white)
            }
            Button {
                viewModel.setLayoutEditMode(!viewModel.layoutEditMode)
            } label: {
                Text(LocalizedStringKey(viewModel.layoutEditMode ? "Done" : "Edit Layout"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(viewModel.layoutEditMode ? .posPrimary : .white)
                    .padding(.horizontal, 12).frame(height: 36)
                    .background(viewModel.layoutEditMode ? Color.white : Color.white.opacity(0.16))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isLoading)
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.16))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            Button {
                session.logOut()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "rectangle.portrait.and.arrow.right").font(.system(size: 12, weight: .bold))
                    Text("Logout").font(.system(size: 13, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 12).frame(height: 36)
                .background(Color.posStatusVoid.opacity(0.75))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
        .background(Color.posPrimaryGradient)
    }

    private var floorBar: some View {
        HStack(spacing: 10) {
            Text("Floor")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.posTextPrimary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(viewModel.floors) { floor in
                        Button {
                            viewModel.selectFloor(floor.id)
                        } label: {
                            Text(floor.nameValue)
                                .font(.system(size: 13, weight: viewModel.selectedFloorId == floor.id ? .bold : .medium))
                                .foregroundColor(viewModel.selectedFloorId == floor.id ? .white : .posTextPrimary)
                                .padding(.horizontal, 14).frame(height: 34)
                                .background(viewModel.selectedFloorId == floor.id ? Color.posPrimary : Color.posSurfaceContainerHigh)
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(viewModel.selectedFloorId == floor.id ? Color.clear : Color.posDivider, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .background(Color.posSurface)
        .overlay(Rectangle().fill(Color.posDivider).frame(height: 1), alignment: .bottom)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.posStatusVoid)
            Text(message).font(.system(size: 13, weight: .medium)).foregroundColor(.posStatusVoid)
            Spacer()
            Button { viewModel.error = nil } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundColor(.posStatusVoid)
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 12).frame(height: 40)
        .background(Color.posStatusVoid.opacity(0.08))
    }

    private var floorPlanPane: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Color.posSurface)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.posDivider, lineWidth: 1))
            if viewModel.isLoading && viewModel.tables.isEmpty {
                ProgressView().scaleEffect(1.2)
            } else if viewModel.visibleTables.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tablecells").font(.system(size: 30)).foregroundColor(.posTextSecondary.opacity(0.5))
                    Text("No tables on this floor").font(.system(size: 14)).foregroundColor(.posTextSecondary)
                }
            } else {
                GeometryReader { geo in
                    ZStack {
                        ForEach(Array(viewModel.visibleTables.enumerated()), id: \.element.id) { index, table in
                            let x = CGFloat(table.posX ?? ((index % 4) * 23 + 4))
                            let y = CGFloat(table.posY ?? ((index / 4) * 24 + 4))
                            let w = CGFloat(table.width ?? 20)
                            let h = CGFloat(table.height ?? 20)
                            tableCard(table, canvas: geo.size)
                                .frame(width: max(96, geo.size.width * w / 100),
                                       height: max(64, geo.size.height * h / 100))
                                .position(x: geo.size.width * (x + w / 2) / 100,
                                          y: geo.size.height * (y + h / 2) / 100)
                        }
                    }
                }
                .padding(4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func tableCard(_ table: DiningTable, canvas: CGSize) -> some View {
        let selected = viewModel.selectedTableId == table.id
        let color = statusColor(table.statusValue)
        let total = viewModel.orderTotalsByTableId[table.id] ?? table.runningTotalValue
        return TableFloorPlanCard(
            table: table,
            selected: selected,
            editMode: viewModel.layoutEditMode,
            canvasSize: canvas,
            mergeLabel: viewModel.mergeLabel(for: table),
            statusText: statusLabel(table.statusValue),
            statusColor: color,
            total: total,
            onSelect: { viewModel.selectTable(table.id) },
            onMove: { x, y in viewModel.moveTable(table.id, posX: x, posY: y) },
            onResize: { w, h in viewModel.resizeTable(table.id, width: w, height: h) },
            onCommit: { Task { await viewModel.saveTableLayout(table.id) } }
        )
    }

    private var selectedPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Selected Table")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.posTextSecondary)
                if let table = viewModel.selectedTable {
                    Text(table.nameValue.isEmpty ? "#\(table.id)" : table.nameValue)
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(.posTextPrimary)
                    let floor = table.floor?.nameValue ?? table.zoneValue
                    Text([floor,
                          L10n.t("%lld seats", table.capacityValue),
                          statusLabel(table.statusValue)].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.system(size: 12))
                        .foregroundColor(.posTextSecondary)
                    Divider()
                    infoLine("Guests", "\(table.guestCountValue)")
                    infoLine("Opened", table.openedAtValue.isEmpty ? "-" : table.openedAtValue)
                    infoLine("Running Total", CurrencyUtils.formatRp(viewModel.orderTotalsByTableId[table.id] ?? table.runningTotalValue))
                    if let summary = viewModel.mergeSummary(for: table.id) {
                        infoLine("Merged with", summary)
                    }
                    HStack {
                        Text("Customer").font(.system(size: 13)).foregroundColor(.posTextSecondary)
                        Spacer()
                        Button {
                            showCustomerPicker = true
                        } label: {
                            Text(viewModel.selectedCustomerName.isEmpty ? "Add customer" : viewModel.selectedCustomerName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.posPrimary)
                                .padding(.horizontal, 10).frame(height: 32)
                                .background(Color.posAccentSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }.buttonStyle(.plain)
                    }
                    Divider()
                    actions(for: table)
                } else {
                    Text("Select a table to see actions")
                        .font(.system(size: 14))
                        .foregroundColor(.posTextSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 30)
                }
            }
            .padding(16)
        }
        .background(Color.posSurface)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.posDivider, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private func actions(for table: DiningTable) -> some View {
        let disabled = viewModel.isUpdatingStatus
        VStack(spacing: 8) {
            if table.isReserved {
                actionButton("Check in", filled: true, disabled: disabled) {
                    Task { _ = await viewModel.checkoutReservation(table.id) }
                }
                actionButton("Add order", filled: false, disabled: disabled) {
                    handleAddOrder()
                }
                actionButton("Cancel reservation", filled: false, disabled: disabled) {
                    showClearConfirm = true
                }
            } else if table.isBillRequested {
                actionButton("View order & pay", filled: true, disabled: disabled) {
                    onViewOrder(viewModel.masterTable(for: table))
                }
                actionButton("Clear table", filled: false, disabled: disabled) {
                    showClearConfirm = true
                }
                mergeActions(for: table, disabled: disabled)
            } else if table.isOccupied {
                actionButton("Add order", filled: true, disabled: disabled) {
                    handleAddOrder()
                }
                actionButton("View order & pay", filled: false, disabled: disabled) {
                    onViewOrder(viewModel.masterTable(for: table))
                }
                actionButton("Ready for bill", filled: false, disabled: disabled) {
                    Task { _ = await viewModel.markBillRequested(table.id) }
                }
                mergeActions(for: table, disabled: disabled)
            } else {
                actionButton("Seat table", filled: true, disabled: disabled) {
                    pendingSeatThenAdd = false
                    guestCountText = table.guestCountValue > 0 ? "\(table.guestCountValue)" : ""
                    showSeatDialog = true
                }
                actionButton("Add order", filled: false, disabled: disabled) {
                    handleAddOrder()
                }
            }
            if viewModel.isUpdatingStatus {
                HStack(spacing: 6) {
                    ProgressView().scaleEffect(0.7)
                    Text("Updating table status...").font(.system(size: 12)).foregroundColor(.posTextSecondary)
                }
            }
        }
    }

    private func actionButton(_ title: String, filled: Bool, disabled: Bool,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(LocalizedStringKey(title))
                .font(.system(size: 14, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: 46)
        }
        .buttonStyle(PosButtonStyle(filled: filled))
        .disabled(disabled)
        .opacity(disabled ? 0.55 : 1)
    }

    private func infoLine(_ label: String, _ value: String) -> some View {
        HStack {
            Text(LocalizedStringKey(label)).font(.system(size: 13)).foregroundColor(.posTextSecondary)
            Spacer()
            Text(value).font(.system(size: 13, weight: .semibold)).foregroundColor(.posTextPrimary)
        }
    }

    private func handleAddOrder() {
        guard let table = viewModel.selectedTable else { return }
        if table.isAvailable || table.isReserved {
            pendingSeatThenAdd = true
            guestCountText = table.guestCountValue > 0 ? "\(table.guestCountValue)" : ""
            showSeatDialog = true
        } else {
            onAddOrder(table)
        }
    }

    private func seatDialog(_ table: DiningTable) -> some View {
        VStack(spacing: 14) {
            Text("Seat table")
                .font(.system(size: 19, weight: .bold))
            Text(L10n.t("Seat %@?", table.nameValue))
                .font(.system(size: 14))
                .foregroundColor(.posTextSecondary)
            TextField("Guest count", text: $guestCountText)
                .keyboardType(.numberPad)
                .textFieldStyle(RoundedBorderTextFieldStyle())
            HStack(spacing: 10) {
                Button("Cancel") {
                    showSeatDialog = false
                    pendingSeatThenAdd = false
                }
                .buttonStyle(PosButtonStyle(filled: false))
                Button("Confirm") {
                    let guests = Int(guestCountText.trimmingCharacters(in: .whitespaces)) ?? 0
                    let shouldAdd = pendingSeatThenAdd
                    showSeatDialog = false
                    pendingSeatThenAdd = false
                    Task {
                        let ok = await viewModel.seatTable(table.id, guestCount: guests > 0 ? guests : nil)
                        if ok && shouldAdd, let updated = viewModel.selectedTable {
                            onAddOrder(updated)
                        }
                    }
                }
                .buttonStyle(PosButtonStyle(filled: true))
            }
        }
        .padding(22)
        .frame(width: 360)
        .background(Color.posSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: Color.black.opacity(0.2), radius: 20, y: 8)
    }

    @ViewBuilder
    private func mergeActions(for table: DiningTable, disabled: Bool) -> some View {
        if !viewModel.isMergedMember(table.id) {
            actionButton("Merge table", filled: false,
                         disabled: disabled || viewModel.merging) {
                mergeSourceId = table.id
            }
        }
        let group = viewModel.groupFor(tableId: table.id)
        let hasMembers = !(group?.memberTableNumbersValue.isEmpty ?? true)
        if hasMembers || viewModel.isMergedMember(table.id) {
            actionButton("Unmerge table", filled: false,
                         disabled: disabled || viewModel.merging) {
                unmergeTargetId = table.id
            }
        }
    }

    private func mergeTargetDialog(sourceId: Int) -> some View {
        let source = viewModel.tables.first { $0.id == sourceId }
        let group = viewModel.groupFor(tableId: sourceId)
        let groupIds = Set((group?.memberTableNumbersValue ?? []) + [group?.masterTableNumberValue ?? "", String(sourceId)])
        let candidates = viewModel.tables.filter { table in
            !groupIds.contains(String(table.id)) &&
                !viewModel.isMergedMember(table.id) &&
                (table.statusValue.uppercased() == DiningTable.statusOccupied ||
                 table.statusValue.uppercased() == DiningTable.statusBillRequested)
        }
        return VStack(spacing: 14) {
            Text("Merge table")
                .font(.system(size: 19, weight: .bold))
            Text(L10n.t("Merge %@ into another table", source?.nameValue ?? "#\(sourceId)"))
                .font(.system(size: 13))
                .foregroundColor(.posTextSecondary)
            if candidates.isEmpty {
                Text("No occupied tables available to merge")
                    .font(.system(size: 13))
                    .foregroundColor(.posTextSecondary)
                    .padding(.vertical, 12)
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(candidates) { table in
                            Button {
                                let targetId = table.id
                                mergeSourceId = nil
                                Task { await viewModel.mergeTables(sourceTableId: sourceId, targetTableId: targetId) }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(table.nameValue.isEmpty ? "#\(table.id)" : table.nameValue)
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundColor(.posTextPrimary)
                                        Text(statusLabel(table.statusValue))
                                            .font(.system(size: 11))
                                            .foregroundColor(statusColor(table.statusValue))
                                    }
                                    Spacer()
                                    Text(CurrencyUtils.formatRp(viewModel.orderTotalsByTableId[table.id] ?? 0))
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(.posAccent)
                                }
                                .padding(12)
                                .background(Color.posSurfaceContainerHigh)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }.buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 280)
            }
            Button("Cancel") { mergeSourceId = nil }
                .buttonStyle(PosButtonStyle(filled: false))
        }
        .padding(22)
        .frame(width: 400)
        .background(Color.posSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: Color.black.opacity(0.2), radius: 20, y: 8)
    }

    private func unmergeDialog(table: DiningTable) -> some View {
        let isMaster = viewModel.groupFor(tableId: table.id)?.masterTableNumberValue == String(table.id)
        return VStack(spacing: 14) {
            Text("Unmerge table")
                .font(.system(size: 19, weight: .bold))
            Text(L10n.t(isMaster ? "Dissolve the merge group for %@" : "Detach %@ from its merge group",
                        table.nameValue.isEmpty ? "#\(table.id)" : table.nameValue))
                .font(.system(size: 14))
                .foregroundColor(.posTextSecondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button("Cancel") { unmergeTargetId = nil }
                    .buttonStyle(PosButtonStyle(filled: false))
                Button("Unmerge") {
                    unmergeTargetId = nil
                    Task { await viewModel.unmergeTable(table.id) }
                }
                .buttonStyle(PosButtonStyle(filled: true))
            }
        }
        .padding(22)
        .frame(width: 380)
        .background(Color.posSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: Color.black.opacity(0.2), radius: 20, y: 8)
    }

    private func statusLabel(_ status: String) -> String {
        switch status.uppercased() {
        case DiningTable.statusAvailable: return L10n.t("Available")
        case DiningTable.statusOccupied: return L10n.t("Occupied")
        case DiningTable.statusReserved: return L10n.t("Reserved")
        case DiningTable.statusBillRequested: return L10n.t("Bill requested")
        default: return status
        }
    }

    private func statusColor(_ status: String) -> Color {
        switch status.uppercased() {
        case DiningTable.statusAvailable: return .posStatusPaid
        case DiningTable.statusOccupied: return .posPrimary
        case DiningTable.statusReserved: return .posBlueAction
        case DiningTable.statusBillRequested: return .posAccent
        default: return .posTextSecondary
        }
    }
}

private struct TableFloorPlanCard: View {
    let table: DiningTable
    let selected: Bool
    let editMode: Bool
    let canvasSize: CGSize
    let mergeLabel: String?
    let statusText: String
    let statusColor: Color
    let total: Double
    let onSelect: () -> Void
    let onMove: (Int, Int) -> Void
    let onResize: (Int, Int) -> Void
    let onCommit: () -> Void

    @State private var moveOrigin: CGPoint?
    @State private var resizeOrigin: CGSize?

    private var content: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Circle().fill(statusColor).frame(width: 7, height: 7)
                Text(table.nameValue.isEmpty ? "#\(table.id)" : table.nameValue)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.posTextPrimary)
                    .lineLimit(1)
            }
            Text(statusText)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(statusColor)
            if let mergeLabel {
                Text(mergeLabel)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.posBlueAction)
                    .lineLimit(1)
            } else if table.guestCountValue > 0 {
                Text(L10n.t("%lld guests", table.guestCountValue))
                    .font(.system(size: 10))
                    .foregroundColor(.posTextSecondary)
            }
            if total > 0 {
                Text(CurrencyUtils.formatRp(total))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.posAccent)
                    .lineLimit(1)
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(selected ? statusColor.opacity(0.14) : Color.posSurfaceContainerHigh)
        .overlay(RoundedRectangle(cornerRadius: 12)
            .stroke(selected ? statusColor : statusColor.opacity(0.35), lineWidth: selected ? 2 : 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    var body: some View {
        if editMode {
            content
                .gesture(moveGesture)
                .overlay(alignment: .bottomTrailing) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(statusColor)
                        .frame(width: 18, height: 18)
                        .padding(4)
                        .highPriorityGesture(resizeGesture)
                }
        } else {
            Button(action: onSelect) { content }
                .buttonStyle(.plain)
        }
    }

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                guard canvasSize.width > 0, canvasSize.height > 0 else { return }
                let start = moveOrigin ?? CGPoint(x: table.posX ?? 10, y: table.posY ?? 10)
                if moveOrigin == nil { moveOrigin = start }
                let dx = Int((value.translation.width / canvasSize.width * 100).rounded())
                let dy = Int((value.translation.height / canvasSize.height * 100).rounded())
                onMove(Int(start.x) + dx, Int(start.y) + dy)
            }
            .onEnded { _ in
                moveOrigin = nil
                onCommit()
            }
    }

    private var resizeGesture: some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                guard canvasSize.width > 0, canvasSize.height > 0 else { return }
                let start = resizeOrigin ?? CGSize(width: table.width ?? 12, height: table.height ?? 12)
                if resizeOrigin == nil { resizeOrigin = start }
                let dw = Int((value.translation.width / canvasSize.width * 100).rounded())
                let dh = Int((value.translation.height / canvasSize.height * 100).rounded())
                onResize(Int(start.width) + dw, Int(start.height) + dh)
            }
            .onEnded { _ in
                resizeOrigin = nil
                onCommit()
            }
    }
}
