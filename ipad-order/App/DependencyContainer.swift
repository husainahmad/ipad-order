import Foundation

final class DependencyContainer {
    let apiClient: APIClient
    let tokenStore: TokenStoring
    let appConfig: AppConfiguring
    let deviceAddressStore: DeviceAddressStoring
    let deviceModeStore: DeviceModeStoring
    let orderDraftStore: OrderDraftStoring
    let authRepository: AuthRepository
    let deviceRepository: DeviceRepository
    let menuRepository: MenuRepositoryProtocol
    let tableRepository: TableRepository
    let orderRepository: OrderRepository
    let customerRepository: CustomerRepository
    let recommendationRepository: RecommendationRepositoryProtocol
    let reportRepository: ReportRepository
    let printer: Printing
    let validateDeviceMode: ValidateDeviceModeUseCase

    init(apiClient: APIClient? = nil,
         tokenStore: TokenStoring = DefaultTokenStore(),
         appConfig: AppConfiguring = DefaultAppConfig(),
         deviceAddressStore: DeviceAddressStoring = DefaultDeviceAddressStore(),
         deviceModeStore: DeviceModeStoring = DefaultDeviceModeStore(),
         orderDraftStore: OrderDraftStoring = UserDefaultsOrderDraftStore(),
         printer: Printing = DefaultPrinter()) {
        let client = apiClient ?? APIClient(tokenStore: tokenStore, config: appConfig)
        self.apiClient = client
        self.tokenStore = tokenStore
        self.appConfig = appConfig
        self.deviceAddressStore = deviceAddressStore
        self.deviceModeStore = deviceModeStore
        self.orderDraftStore = orderDraftStore
        self.printer = printer
        self.authRepository = client
        self.deviceRepository = client
        self.menuRepository = MenuRepository(client: client)
        self.tableRepository = client
        self.orderRepository = client
        self.customerRepository = client
        self.recommendationRepository = RecommendationRepository(client: client)
        self.reportRepository = client
        self.validateDeviceMode = ValidateDeviceModeUseCase(deviceRepository: client,
                                                            deviceModeStore: deviceModeStore)
    }

    static func live() -> DependencyContainer {
        DependencyContainer()
    }

    @MainActor
    func makeOrderFormViewModel() -> OrderFormViewModel {
        OrderFormViewModel(draftStore: orderDraftStore,
                           usernameProvider: { [tokenStore] in tokenStore.username },
                           orderRepository: orderRepository,
                           menuRepository: menuRepository,
                           recommendationRepository: recommendationRepository)
    }

    @MainActor
    func makeOrdersViewModel() -> OrdersViewModel {
        OrdersViewModel(orderRepository: orderRepository,
                        reportRepository: reportRepository,
                        printer: printer)
    }

    @MainActor
    func makeLoginViewModel() -> LoginViewModel {
        LoginViewModel(authRepository: authRepository,
                       tokenStore: tokenStore,
                       deviceAddressStore: deviceAddressStore,
                       validateDeviceMode: validateDeviceMode)
    }

    @MainActor
    func makeCustomerPickerViewModel() -> CustomerPickerViewModel {
        CustomerPickerViewModel(customerRepository: customerRepository)
    }

    @MainActor
    func makeTableSelectionViewModel() -> TableSelectionViewModel {
        TableSelectionViewModel(tableRepository: tableRepository,
                                orderRepository: orderRepository)
    }

    @MainActor
    func makeTableOrderViewModel(tableId: Int) -> TableOrderViewModel {
        TableOrderViewModel(tableId: tableId,
                            tableRepository: tableRepository,
                            orderRepository: orderRepository,
                            menuRepository: menuRepository,
                            recommendationRepository: recommendationRepository)
    }

    @MainActor
    func makeTableBillViewModel(tableId: Int) -> TableBillViewModel {
        TableBillViewModel(tableId: tableId,
                           tableRepository: tableRepository,
                           orderRepository: orderRepository,
                           printer: printer)
    }
}
