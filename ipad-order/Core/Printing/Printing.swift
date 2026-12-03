import Foundation

protocol Printing {
    func print(_ text: String, completion: @escaping (Result<Void, Error>) -> Void)
    func printUnicodeTest(completion: @escaping (Result<Void, Error>) -> Void)
}

struct DefaultPrinter: Printing {
    func print(_ text: String, completion: @escaping (Result<Void, Error>) -> Void) {
        PrinterManager.print(text, completion: completion)
    }

    func printUnicodeTest(completion: @escaping (Result<Void, Error>) -> Void) {
        PrinterManager.printUnicodeTest(completion: completion)
    }
}
