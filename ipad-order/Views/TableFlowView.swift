import SwiftUI

struct TableFlowView: View {
    let container: DependencyContainer
    @StateObject private var selectionViewModel: TableSelectionViewModel
    @State private var route: Route = .selection
    @State private var selectedCustomer = ""

    private enum Route: Equatable {
        case selection
        case order(tableId: Int)
        case bill(tableId: Int)
    }

    @MainActor
    init(container: DependencyContainer) {
        self.container = container
        _selectionViewModel = StateObject(wrappedValue: container.makeTableSelectionViewModel())
    }

    var body: some View {
        Group {
            switch route {
            case .selection:
                TableSelectionView(viewModel: selectionViewModel,
                                   onAddOrder: { table in
                                       selectedCustomer = selectionViewModel.customersByTableId[table.id] ?? ""
                                       route = .order(tableId: table.id)
                                   },
                                   onViewOrder: { table in
                                       route = .bill(tableId: table.id)
                                   })
            case .order(let tableId):
                TableOrderView(tableId: tableId,
                               container: container,
                               initialCustomer: selectedCustomer,
                               onBack: {
                                   route = .selection
                                   Task { await selectionViewModel.refresh() }
                               },
                               onOrderSent: {
                                   route = .selection
                                   Task { await selectionViewModel.refresh() }
                               })
            case .bill(let tableId):
                TableBillView(tableId: tableId,
                              container: container,
                              onBack: {
                                  route = .selection
                                  Task { await selectionViewModel.refresh() }
                              },
                              onBillPaid: {
                                  route = .selection
                                  Task { await selectionViewModel.refresh() }
                              })
            }
        }
    }
}
