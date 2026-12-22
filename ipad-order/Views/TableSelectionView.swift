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
                PosErrorBanner(message: error, onDismiss: { viewModel.error = nil })
            }
            GeometryReader { proxy in
                let sideWidth = min(340, max(240, proxy.size.width * 0.28))
                HStack(alignment: .top, spacing: 12) {
                    floorPlanPane
                    selectedPane
                        .frame(width: sideWidth)
                }
                .padding(12)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                .background(Color.posBgLight)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        PosTopBar(icon: "tablecells.fill",
                  title: L10n.t("Table Order"),
                  subtitle: L10n.t("Cashier: %@", session.username)) {
            PosTopBarButton(title: "Refresh", icon: "arrow.clockwise") {
                Task { await viewModel.refresh() }
            }
            .disabled(viewModel.isLoading)
            if viewModel.savingLayout {
                ProgressView().scaleEffect(0.7).tint(.white)
            }
            PosTopBarButton(title: viewModel.layoutEditMode ? "Done" : "Edit Layout",
                            icon: viewModel.layoutEditMode ? "checkmark" : "rectangle.and.pencil.and.ellipsis",
                            role: viewModel.layoutEditMode ? .highlighted : .normal) {
                viewModel.setLayoutEditMode(!viewModel.layoutEditMode)
            }
            .disabled(viewModel.isLoading)
            PosTopBarButton(title: nil, icon: "gearshape.fill", accessibilityLabel: "Settings") {
                showSettings = true
            }
            PosTopBarButton(title: "Logout",
                            icon: "rectangle.portrait.and.arrow.right",
                            role: .destructive) {
                session.logOut()
            }
        }
    }

    private var floorBar: some View {
        HStack(spacing: 10) {
            Text("Floor")
                .font(PosTypography.labelBold)
                .foregroundColor(.posTextPrimary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(viewModel.floors) { floor in
                        Button {
                            viewModel.selectFloor(floor.id)
                        } label: {
                            Text(floor.nameValue)
                                .font(viewModel.selectedFloorId == floor.id ? PosTypography.labelBold : PosTypography.labelMedium)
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
            if viewModel.layoutEditMode {
                HStack(spacing: 6) {
                    Image(systemName: "hand.draw")
                    Text(LocalizedStringKey("Drag a table to move · drag corner to resize"))
                        .lineLimit(1)
                }
                .font(PosTypography.captionSemibold)
                .foregroundColor(.posAccent)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .background(Color.posSurface)
        .overlay(Rectangle().fill(Color.posDivider).frame(height: 1), alignment: .bottom)
    }

    private var floorPlanPane: some View {
        ZStack {
            RoundedRectangle(cornerRadius: PosShape.cornerLarge).fill(Color.posSurface)
                .overlay(RoundedRectangle(cornerRadius: PosShape.cornerLarge).stroke(Color.posDivider, lineWidth: 1))
            if viewModel.isLoading && viewModel.tables.isEmpty {
                PosLoadingState()
            } else if viewModel.visibleTables.isEmpty {
                PosEmptyState(icon: "tablecells", title: "No tables on this floor")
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
                    .coordinateSpace(name: TableFloorPlanCard.canvasSpace)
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
        let idx = viewModel.visibleTables.firstIndex(where: { $0.id == table.id }) ?? 0
        return TableFloorPlanCard(
            table: table,
            selected: selected,
            editMode: viewModel.layoutEditMode,
            canvasSize: canvas,
            displayX: Int(table.posX ?? ((idx % 4) * 23 + 4)),
            displayY: Int(table.posY ?? ((idx / 4) * 24 + 4)),
            displayWidth: Int(table.width ?? 20),
            displayHeight: Int(table.height ?? 20),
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
                    .font(PosTypography.captionSemibold)
                    .foregroundColor(.posTextSecondary)
                if let table = viewModel.selectedTable {
                    Text(table.nameValue.isEmpty ? "#\(table.id)" : table.nameValue)
                        .font(PosTypography.largeTitle)
                        .foregroundColor(.posTextPrimary)
                    let floor = table.floor?.nameValue ?? table.zoneValue
                    Text([floor,
                          L10n.t("%lld seats", table.capacityValue),
                          statusLabel(table.statusValue)].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(PosTypography.caption)
                        .foregroundColor(.posTextSecondary)
                    Divider()
                    infoLine("Guests", "\(table.guestCountValue)")
                    infoLine("Opened", table.openedAtValue.isEmpty ? "-" : table.openedAtValue)
                    infoLine("Running Total", CurrencyUtils.formatRp(viewModel.orderTotalsByTableId[table.id] ?? table.runningTotalValue))
                    if let summary = viewModel.mergeSummary(for: table.id) {
                        infoLine("Merged with", summary)
                    }
                    HStack {
                        Text("Customer").font(PosTypography.label).foregroundColor(.posTextSecondary)
                        Spacer()
                        Button {
                            showCustomerPicker = true
                        } label: {
                            Text(viewModel.selectedCustomerName.isEmpty ? "Add customer" : viewModel.selectedCustomerName)
                                .font(PosTypography.captionSemibold)
                                .foregroundColor(.posPrimary)
                                .padding(.horizontal, 10).frame(height: 32)
                                .background(Color.posAccentSoft)
                                .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerSmall))
                        }.buttonStyle(.plain)
                    }
                    Divider()
                    actions(for: table)
                        .disabled(viewModel.layoutEditMode)
                        .opacity(viewModel.layoutEditMode ? 0.5 : 1)
                } else {
                    Text("Select a table to see actions")
                        .font(PosTypography.body)
                        .foregroundColor(.posTextSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 30)
                }
            }
            .padding(16)
        }
        .background(Color.posSurface)
        .overlay(RoundedRectangle(cornerRadius: PosShape.cornerLarge).stroke(Color.posDivider, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerLarge))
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
                    Text("Updating table status...").font(PosTypography.caption).foregroundColor(.posTextSecondary)
                }
            }
        }
    }

    private func actionButton(_ title: String, filled: Bool, disabled: Bool,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(LocalizedStringKey(title))
                .font(PosTypography.bodyBold)
                .frame(maxWidth: .infinity, minHeight: 46)
        }
        .buttonStyle(PosButtonStyle(filled: filled))
        .disabled(disabled)
        .opacity(disabled ? 0.55 : 1)
    }

    private func infoLine(_ label: String, _ value: String) -> some View {
        HStack {
            Text(LocalizedStringKey(label)).font(PosTypography.label).foregroundColor(.posTextSecondary)
            Spacer()
            Text(value).font(PosTypography.labelSemibold).foregroundColor(.posTextPrimary)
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
        PosDialog(width: 360) {
            VStack(spacing: 14) {
                Text("Seat table")
                    .font(PosTypography.screenTitle)
                    .foregroundColor(.posTextPrimary)
                Text(L10n.t("Seat %@?", table.nameValue))
                    .font(PosTypography.body)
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
        }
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
        return PosDialog(width: 400) {
            VStack(spacing: 14) {
                Text("Merge table")
                    .font(PosTypography.screenTitle)
                    .foregroundColor(.posTextPrimary)
                Text(L10n.t("Merge %@ into another table", source?.nameValue ?? "#\(sourceId)"))
                    .font(PosTypography.caption)
                    .foregroundColor(.posTextSecondary)
                if candidates.isEmpty {
                    Text("No occupied tables available to merge")
                        .font(PosTypography.caption)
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
                                                .font(PosTypography.bodyBold)
                                                .foregroundColor(.posTextPrimary)
                                            Text(statusLabel(table.statusValue))
                                                .font(PosTypography.micro)
                                                .foregroundColor(statusColor(table.statusValue))
                                        }
                                        Spacer()
                                        Text(CurrencyUtils.formatRp(viewModel.orderTotalsByTableId[table.id] ?? 0))
                                            .font(PosTypography.price)
                                            .foregroundColor(.posAccent)
                                    }
                                    .padding(12)
                                    .background(Color.posSurfaceContainerHigh)
                                    .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerMedium))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxHeight: 280)
                }
                Button("Cancel") { mergeSourceId = nil }
                    .buttonStyle(PosButtonStyle(filled: false))
            }
        }
    }

    private func unmergeDialog(table: DiningTable) -> some View {
        let isMaster = viewModel.groupFor(tableId: table.id)?.masterTableNumberValue == String(table.id)
        return PosDialog(width: 380) {
            VStack(spacing: 14) {
                Text("Unmerge table")
                    .font(PosTypography.screenTitle)
                    .foregroundColor(.posTextPrimary)
                Text(L10n.t(isMaster ? "Dissolve the merge group for %@" : "Detach %@ from its merge group",
                            table.nameValue.isEmpty ? "#\(table.id)" : table.nameValue))
                    .font(PosTypography.body)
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
        }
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
    let displayX: Int
    let displayY: Int
    let displayWidth: Int
    let displayHeight: Int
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
                    .font(PosTypography.labelBold)
                    .foregroundColor(.posTextPrimary)
                    .lineLimit(1)
            }
            Text(statusText)
                .font(PosTypography.microBold)
                .foregroundColor(statusColor)
            if let mergeLabel {
                Text(mergeLabel)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.posBlueAction)
                    .lineLimit(1)
            } else if table.guestCountValue > 0 {
                Text(L10n.t("%lld guests", table.guestCountValue))
                    .font(PosTypography.micro)
                    .foregroundColor(.posTextSecondary)
            }
            if total > 0 {
                Text(CurrencyUtils.formatRp(total))
                    .font(PosTypography.microBold)
                    .foregroundColor(.posAccent)
                    .lineLimit(1)
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(selected ? statusColor.opacity(0.14) : Color.posSurfaceContainerHigh)
        .overlay(RoundedRectangle(cornerRadius: PosShape.cornerMedium)
            .stroke(selected ? statusColor : statusColor.opacity(0.35), lineWidth: selected ? 2 : 1))
        .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerMedium))
    }

    static let canvasSpace = "FloorPlanCanvas"

    var body: some View {
        if editMode {
            content
                .contentShape(Rectangle())
                .gesture(moveGesture)
                .overlay(alignment: .bottomTrailing) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(statusColor)
                        .frame(width: 18, height: 18)
                        .padding(4)
                        .frame(width: 44, height: 44, alignment: .bottomTrailing)
                        .contentShape(Rectangle())
                        .highPriorityGesture(resizeGesture)
                        .accessibilityLabel(Text(LocalizedStringKey("Resize table")))
                }
        } else {
            Button(action: onSelect) { content }
                .buttonStyle(.plain)
        }
    }

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named(Self.canvasSpace))
            .onChanged { value in
                guard canvasSize.width > 0, canvasSize.height > 0 else { return }
                let start = moveOrigin ?? CGPoint(x: displayX, y: displayY)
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
        DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.canvasSpace))
            .onChanged { value in
                guard canvasSize.width > 0, canvasSize.height > 0 else { return }
                let start = resizeOrigin ?? CGSize(width: displayWidth, height: displayHeight)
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
