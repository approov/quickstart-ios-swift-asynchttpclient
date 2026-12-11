// MIT License
//
// Copyright (c) 2016-present, Approov Ltd.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files
// (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge,
// publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so,
// subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR
// ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH
// THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

// Calls the Shapes API with AsyncHTTPClient and turns each response or error into a ShapesResult for the screen.
// You do not need to change it to add Approov: the tutorial steps are in ViewController.swift.

import Foundation
import AsyncHTTPClient
// Once the Approov package is added to the target, the client also takes an ApproovHTTPClient, and Approov errors
// are shown with their own explanation
#if canImport(ApproovAsyncHTTPClient)
import ApproovAsyncHTTPClient
#endif

// The four shapes the API returns
enum ShapeKind: String, CaseIterable {
    case circle, square, triangle, rectangle

    var name: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

// The graphic in the middle of the screen
enum StageGraphic: Equatable {
    case idle               // dashed outline, before the first request and while loading
    case hello              // tick
    case rejected           // dashed outline and a cross
    case noResponse         // dashed outline and "!"
    case shape(ShapeKind)   // the shape in its colour
    case unknownShape       // dashed outline, for a shape the app does not know

    var accessibilityLabel: String {
        switch self {
        case .idle: return "No shape yet"
        case .hello: return "Connected"
        case .rejected: return "Request rejected"
        case .noResponse: return "No response"
        case .shape(let kind): return kind.name
        case .unknownShape: return "Unknown shape"
        }
    }
}

// The colour of the status pill
enum ResultTone {
    case ok, error, network
}

// What the screen shows for one request
struct ShapesResult {
    var stage: StageGraphic
    var pill: String                // HTTP status, "Not sent" or "No response"
    var tone: ResultTone
    var code: String? = nil         // error.code from the API
    var title: String
    var body: String? = nil
    var hint: String? = nil         // shown under "What to check"
    var requestID: String? = nil
    var installSignature: String? = nil // message_signature.install from a shape response
    var logStatus: String           // HTTP status, "not-sent" or "no-response"
}

final class ShapesClient {
    static let helloURL = URL(string: "https://shapes.approov.io/hello")!
    static let quickstartHeader = "X-Approov-Quickstart"
    static let timeout: TimeInterval = 15
    static let maxBodySize = 1024 * 1024

    // The two ways AsyncHTTPClient runs a request: Swift concurrency (async/await) and a SwiftNIO EventLoopFuture
    enum API {
        case asyncAwait, eventLoopFuture
    }

    typealias ExecuteAsync = (HTTPClientRequest) async throws -> HTTPClientResponse
    typealias ExecuteFuture = (HTTPClient.Request, @escaping (Result<HTTPClient.Response, Error>) -> Void) -> Void

    let shapesURL: URL
    let apiKeyHeader: String
    let apiKey: String
    let quickstartID: String
    private let executeAsync: ExecuteAsync
    private let executeFuture: ExecuteFuture

    // true while a request is in flight; only read and written on the main queue
    private(set) var isBusy = false

    // Uses the app's HTTPClient
    convenience init(httpClient: HTTPClient, shapesURL: URL, apiKeyHeader: String, apiKey: String, quickstartID: String) {
        self.init(shapesURL: shapesURL, apiKeyHeader: apiKeyHeader, apiKey: apiKey, quickstartID: quickstartID,
                  executeAsync: { request in
                      try await httpClient.execute(request, timeout: .seconds(Int64(ShapesClient.timeout)))
                  },
                  executeFuture: { request, done in
                      httpClient.execute(request: request).whenComplete(done)
                  })
    }

    #if canImport(ApproovAsyncHTTPClient)
    // Uses the app's ApproovHTTPClient, which adds the Approov token and pins the connection
    convenience init(httpClient: ApproovHTTPClient, shapesURL: URL, apiKeyHeader: String, apiKey: String,
                     quickstartID: String) {
        self.init(shapesURL: shapesURL, apiKeyHeader: apiKeyHeader, apiKey: apiKey, quickstartID: quickstartID,
                  executeAsync: { request in
                      try await httpClient.execute(request, timeout: .seconds(Int64(ShapesClient.timeout)))
                  },
                  executeFuture: { request, done in
                      httpClient.execute(request: request).whenComplete(done)
                  })
    }
    #endif

    private init(shapesURL: URL, apiKeyHeader: String, apiKey: String, quickstartID: String,
                 executeAsync: @escaping ExecuteAsync, executeFuture: @escaping ExecuteFuture) {
        self.shapesURL = shapesURL
        self.apiKeyHeader = apiKeyHeader
        self.apiKey = apiKey
        self.quickstartID = quickstartID
        self.executeAsync = executeAsync
        self.executeFuture = executeFuture
    }

    // Calls /hello. Returns false and does nothing while another request is in flight.
    @discardableResult
    func sayHello(completion: @escaping (ShapesResult) -> Void) -> Bool {
        return send(ShapesClient.helloURL, isHello: true, api: .asyncAwait, completion: completion)
    }

    // Calls the configured shapes URL. Returns false and does nothing while another request is in flight.
    @discardableResult
    func getShape(using api: API = .asyncAwait, completion: @escaping (ShapesResult) -> Void) -> Bool {
        return send(shapesURL, isHello: false, api: api, completion: completion)
    }

    private func send(_ url: URL, isHello: Bool, api: API, completion: @escaping (ShapesResult) -> Void) -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        // Delivers the first result only, on the main queue: the response, or the timeout below, whichever comes first
        var finished = false
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
        let finish = { (result: ShapesResult) in
            guard !finished else { return }
            finished = true
            timer.cancel()
            NSLog("%@", ShapesClient.logLine(path: url.path, result: result))
            self.isBusy = false
            completion(result)
        }
        let deliver = { (result: ShapesResult) in
            DispatchQueue.main.async { finish(result) }
        }
        let headers = [(apiKeyHeader, apiKey), (ShapesClient.quickstartHeader, quickstartID)]
        var cancel: (() -> Void)? = nil
        switch api {
        case .asyncAwait:
            var request = HTTPClientRequest(url: url.absoluteString)
            for (name, value) in headers {
                request.headers.add(name: name, value: value)
            }
            let execute = executeAsync
            let task = Task {
                do {
                    let response = try await execute(request)
                    // The body is read on any status
                    let body = try await response.body.collect(upTo: ShapesClient.maxBodySize)
                    deliver(ShapesClient.result(status: Int(response.status.code),
                                                requestIDHeader: response.headers.first(name: "X-Request-ID"),
                                                data: Data(body.readableBytesView), isHello: isHello))
                } catch {
                    deliver(ShapesClient.result(for: error))
                }
            }
            cancel = { task.cancel() }
        case .eventLoopFuture:
            do {
                var request = try HTTPClient.Request(url: url.absoluteString, method: .GET)
                for (name, value) in headers {
                    request.headers.add(name: name, value: value)
                }
                executeFuture(request) { result in
                    switch result {
                    case .success(let response):
                        // The body is read on any status
                        deliver(ShapesClient.result(status: Int(response.status.code),
                                                    requestIDHeader: response.headers.first(name: "X-Request-ID"),
                                                    data: response.body.map { Data($0.readableBytesView) },
                                                    isHello: isHello))
                    case .failure(let error):
                        deliver(ShapesClient.result(for: error))
                    }
                }
            } catch {
                deliver(ShapesClient.result(for: error))
            }
        }
        // The 15 seconds cover the whole request, including the time Approov takes to fetch a token. A strict
        // timer fires on time; asyncAfter may fire more than a second late.
        timer.schedule(deadline: .now() + ShapesClient.timeout, leeway: .milliseconds(20))
        timer.setEventHandler {
            cancel?()
            finish(ShapesClient.timedOut())
        }
        timer.resume()
        return true
    }

    // One line per result, for support tickets: Shapes GET /v3/shapes 400 token_missing <request ID>
    static func logLine(path: String, result: ShapesResult) -> String {
        return "Shapes GET \(path) \(result.logStatus) \(result.code ?? "-") \(result.requestID ?? "-")"
    }

    // MARK: - Responses

    static func result(status: Int, requestIDHeader: String?, data: Data?, isHello: Bool) -> ShapesResult {
        // Every response except /hello is JSON. A body that is not JSON counts as having no error object.
        let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
        let error = json?["error"] as? [String: Any]
        let requestID = nonEmpty(error?["request_id"] as? String) ?? nonEmpty(requestIDHeader)
        let code = nonEmpty(error?["code"] as? String)
        let pill = String(status)

        if (200...299).contains(status) {
            if isHello {
                return ShapesResult(stage: .hello, pill: pill, tone: .ok, title: "Connected",
                                    body: "The app reached shapes.approov.io.", requestID: requestID, logStatus: pill)
            }
            let shape = json?["shape"] as? String
            let install = (json?["message_signature"] as? [String: Any])?["install"] as? String
            if let shape = shape, let kind = ShapeKind(rawValue: shape.lowercased()) {
                return ShapesResult(stage: .shape(kind), pill: pill, tone: .ok, title: kind.name,
                                    body: json?["status"] as? String, requestID: requestID,
                                    installSignature: install, logStatus: pill)
            }
            return ShapesResult(stage: .unknownShape, pill: pill, tone: .ok, title: shape ?? "",
                                body: "Unknown shape", requestID: requestID, installSignature: install, logStatus: pill)
        }

        if status >= 500 {
            return ShapesResult(stage: .rejected, pill: pill, tone: .error, code: code, title: "The server failed",
                                hint: "Try again. If it keeps failing, send the request ID to Approov support.",
                                requestID: requestID, logStatus: pill)
        }

        if let error = error {
            let reason = nonEmpty(error["reason"] as? String) ?? "Request rejected"
            return ShapesResult(stage: .rejected, pill: pill, tone: .error, code: code,
                                title: reason.prefix(1).uppercased() + reason.dropFirst(),
                                hint: nonEmpty(error["hint"] as? String), requestID: requestID, logStatus: pill)
        }
        return ShapesResult(stage: .rejected, pill: pill, tone: .error,
                            title: nonEmpty(json?["status"] as? String) ?? "Request rejected",
                            hint: "Check that the URL is https://shapes.approov.io and nothing between the app and the API blocks the request.",
                            requestID: requestID, logStatus: pill)
    }

    // MARK: - Errors

    static func result(for error: Error) -> ShapesResult {
        #if canImport(ApproovAsyncHTTPClient)
        if let approovError = error as? ApproovError {
            return result(for: approovError)
        }
        #endif
        if let clientError = error as? HTTPClientError {
            switch clientError {
            case .deadlineExceeded, .readTimeout:
                return timedOut()
            default:
                // HTTPClientError has no message of its own, so show its name, for example connectTimeout
                return noResponse(message: "AsyncHTTPClient error: \(clientError)")
            }
        }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            switch nsError.code {
            case NSURLErrorServerCertificateUntrusted, NSURLErrorServerCertificateHasBadDate,
                 NSURLErrorServerCertificateHasUnknownRoot, NSURLErrorServerCertificateNotYetValid:
                // the Approov pinning check, or the platform's own certificate check, refused the connection
                return pinning(message: nsError.localizedDescription)
            case NSURLErrorTimedOut:
                return timedOut()
            default:
                break
            }
            #if canImport(ApproovAsyncHTTPClient)
            // ApproovHTTPClient refuses a request it cannot protect, for example a client set up with a proxy,
            // with a message that starts with "ApproovService:"
            if nsError.localizedDescription.hasPrefix("ApproovService:") {
                return notSetUp(message: nsError.localizedDescription)
            }
            #endif
        }
        return noResponse(message: message(for: error))
    }

    #if canImport(ApproovAsyncHTTPClient)
    static func result(for error: ApproovError) -> ShapesResult {
        switch error {
        case let .rejectionError(message, arc, reasons):
            var hint = "ARC: \(arc)."
            if !reasons.isEmpty {
                hint += " Rejection reasons: \(reasons)."
            }
            hint += " Send the ARC to Approov support to find out why."
            return notSent(stage: .rejected, tone: .error, title: "The device failed Approov's checks",
                           body: message, hint: hint)
        case let .networkingError(message):
            return notSent(stage: .noResponse, tone: .network, title: "Approov couldn't reach its service",
                           body: message, hint: "Check that the device is online, then try again.")
        case let .pinningError(message):
            return pinning(message: message)
        case let .initializationFailure(message), let .configurationError(message), let .permanentError(message),
             let .runtimeError(message):
            return notSetUp(message: message)
        }
    }
    #endif

    static func pinning(message: String) -> ShapesResult {
        return notSent(stage: .rejected, tone: .error, title: "The connection failed Approov's pinning check",
                       body: message,
                       hint: "A proxy such as Charles or mitmproxy is intercepting the traffic, or the API's certificate changed. Turn the proxy off and try again.")
    }

    static func notSetUp(message: String) -> ShapesResult {
        return notSent(stage: .rejected, tone: .error, title: "Approov isn't set up correctly", body: message,
                       hint: "Check the Approov setup steps in this quickstart's README: the config string, and that the SDK starts before the first request.")
    }

    static func notSent(stage: StageGraphic, tone: ResultTone, title: String, body: String, hint: String) -> ShapesResult {
        return ShapesResult(stage: stage, pill: "Not sent", tone: tone, title: title, body: body, hint: hint,
                            logStatus: "not-sent")
    }

    static func timedOut() -> ShapesResult {
        return noResponse(message: "The request timed out after \(Int(timeout)) seconds.")
    }

    static func noResponse(message: String) -> ShapesResult {
        return ShapesResult(stage: .noResponse, pill: "No response", tone: .network, title: "Couldn't reach the server",
                            body: message,
                            hint: "Check that the device is online and the URL is https://shapes.approov.io. A proxy can also cause this.",
                            logStatus: "no-response")
    }

    // The platform's message for an error. Errors from the Network framework describe themselves, for example
    // "POSIXErrorCode(rawValue: 61): Connection refused"; the generic "The operation couldn't be completed" is
    // replaced by that description.
    private static func message(for error: Error) -> String {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain || error is LocalizedError {
            return nsError.localizedDescription
        }
        return String(describing: error)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value = value, !value.isEmpty else { return nil }
        return value
    }
}
