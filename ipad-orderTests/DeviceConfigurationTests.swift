import Foundation
import Testing
@testable import ipad_order

struct DeviceConfigurationTests {

    @Test func decodesKnownDeviceConfigurationFields() throws {
        let data = Data("""
        {"httpStatus":200,"data":{"deviceMode":"CASHIER_POS","payments":["CASH","QR"],"orderTypes":["DINE_IN"],"tableIds":[1,2],"label":"POS-01"}}
        """.utf8)

        let response = try JSONDecoder().decode(ApiResponse<DeviceConfiguration>.self, from: data)
        let configuration = try #require(response.data)

        #expect(configuration.payments == ["CASH", "QR"])
        #expect(configuration.orderTypes == ["DINE_IN"])
        #expect(configuration.tableIds == [1, 2])
        #expect(configuration.label == "POS-01")
        #expect(configuration.deviceMode == "CASHIER_POS")
        #expect(configuration.resolvedMode == .cashierPOS)
        #expect(!configuration.isQuickOrder)
    }

    @Test func missingFieldsDefaultToEmpty() throws {
        let data = Data("""
        {"httpStatus":200,"data":{"payments":["CARD"]}}
        """.utf8)

        let response = try JSONDecoder().decode(ApiResponse<DeviceConfiguration>.self, from: data)
        let configuration = try #require(response.data)

        #expect(configuration.payments == ["CARD"])
        #expect(configuration.orderTypes.isEmpty)
        #expect(configuration.tableIds.isEmpty)
        #expect(configuration.label.isEmpty)
        #expect(configuration.deviceMode.isEmpty)
        #expect(configuration.resolvedMode == .cashierPOS)
        #expect(!configuration.isQuickOrder)
    }

    @Test func quickOrderModeIsDetectedFromExplicitField() throws {
        let data = Data("""
        {"httpStatus":200,"data":{"deviceMode":"QUICK_ORDER","label":"Counter"}}
        """.utf8)

        let response = try JSONDecoder().decode(ApiResponse<DeviceConfiguration>.self, from: data)
        let configuration = try #require(response.data)

        #expect(configuration.resolvedMode == .quickOrder)
        #expect(configuration.isQuickOrder)
    }

    @Test func quickOrderModeIsInferredWhenFieldIsMissing() throws {
        let data = Data("""
        {"httpStatus":200,"data":{"label":"Counter"}}
        """.utf8)

        let response = try JSONDecoder().decode(ApiResponse<DeviceConfiguration>.self, from: data)
        let configuration = try #require(response.data)

        #expect(configuration.resolvedMode == .quickOrder)
        #expect(configuration.isQuickOrder)
    }

    @Test func explicitModeTakesPrecedenceOverConfigurationShape() throws {
        let data = Data("""
        {"httpStatus":200,"data":{"deviceMode":"TABLE_ORDER","label":"Counter"}}
        """.utf8)

        let response = try JSONDecoder().decode(ApiResponse<DeviceConfiguration>.self, from: data)
        let configuration = try #require(response.data)

        #expect(configuration.resolvedMode == .tableOrder)
        #expect(!configuration.isQuickOrder)
    }
}
