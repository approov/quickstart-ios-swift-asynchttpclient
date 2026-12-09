// MIT License
//
// Copyright (c) 2016-present, Critical Blue Ltd.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
// documentation files (the "Software"), to deal in the Software without restriction, including without limitation the
// rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to
// permit persons to whom the Software is furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all copies or substantial portions of the
// Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE
// WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
// COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
// OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

// *** UNCOMMENT THE LINE BELOW FOR APPROOV ***
// import ApproovAsyncHTTPClient
import AsyncHTTPClient
import UIKit


class ViewController: UIViewController {
    
    @IBOutlet weak var statusImageView: UIImageView!
    @IBOutlet weak var statusTextView: UILabel!

    let httpClient = HTTPClient(eventLoopGroupProvider: .createNew)
    // *** UNCOMMENT THE LINE BELOW FOR APPROOV (and comment the line above) ***
    // let httpClient: ApproovHTTPClient = ApproovHTTPClient(eventLoopGroupProvider: .createNew)

    // API key for https://shapes.approov.io/v1/shapes and https://shapes.approov.io/v3/shapes
    let apiKeyHeaderName = "Api-Key"
    let apiSecretKey = "yXClypapWNHIifHUWmBIyPFAm"
    // *** UNCOMMENT THE LINE BELOW FOR APPROOV SECRETS PROTECTION (and comment the line above) ***
    // let apiSecretKey = "shapes_api_key_placeholder"

    // URL for shapes API
    let shapesURL = URL(string: "https://shapes.approov.io/v1/shapes")!
    // *** UNCOMMENT THE LINE BELOW FOR APPROOV API PROTECTION (and comment the line above) ***
    // let shapesURL = URL(string: "https://shapes.approov.io/v3/shapes")!

    // Sent on every request in the X-Approov-Quickstart header
    let quickstartID = "quickstart-ios-swift-asynchttpclient"

    // Makes the requests and reads the results (see ShapesClient.swift)
    lazy var shapesClient = ShapesClient(
        httpClient: httpClient,
        shapesURL: shapesURL,
        apiKeyHeader: apiKeyHeaderName,
        apiKey: apiSecretKey,
        quickstartID: quickstartID)

    deinit {
        // Make sure the http client is shut down when we're done with it.
        httpClient.shutdown({error in /* ignore any errors as we are shutting down the view */})
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // *** UNCOMMENT THE LINE BELOW FOR APPROOV ***
        // try! ApproovService.initialize(config: "<enter-your-config-string-here>")
        // *** UNCOMMENT THE LINE BELOW FOR APPROOV SECRETS PROTECTION ***
        // ApproovService.addSubstitutionHeader(header: apiKeyHeaderName, prefix: nil)
    }

    /*
     * Check unprotected hello endpoint
     */
    @IBAction func checkHello() {
        let started = shapesClient.sayHello { result in
            self.show(result)
        }
        if started {
            statusImageView.image = UIImage(named: "approov")
            statusTextView.text = "Checking connectivity..."
        }
    }

    /*
     * Check Approov-protected shapes endpoint
     */
    @IBAction func checkShape() {
        checkShapeAsyncAwait()
        /*
         * EITHER
         *     uncomment the checkShapeAsyncAwait() call above for using AsyncHTTPClient with Swift concurrency
         *     (async/await) and comment out the call to checkShapeEventLoopFuture() below
         * OR
         *     uncomment the checkShapeEventLoopFuture() call below for using AsyncHTTPClient with a SwiftNIO
         *     EventLoopFuture and comment out the call to checkShapeAsyncAwait() above
         */
        // checkShapeEventLoopFuture()
    }

    /*
     * Check Approov-protected shapes endpoint using Swift concurrency async/await
     */
    func checkShapeAsyncAwait() {
        let started = shapesClient.getShape(using: .asyncAwait) { result in
            self.show(result)
        }
        if started {
            statusImageView.image = UIImage(named: "approov")
            statusTextView.text = "Checking app authenticity (async/await)..."
        }
    }

    /*
     * Check Approov-protected shapes endpoint using a SwiftNIO EventLoopFuture
     */
    func checkShapeEventLoopFuture() {
        let started = shapesClient.getShape(using: .eventLoopFuture) { result in
            self.show(result)
        }
        if started {
            statusImageView.image = UIImage(named: "approov")
            statusTextView.text = "Checking app authenticity (background task)..."
        }
    }

    // Show the result of a request
    func show(_ result: ShapesResult) {
        switch result.stage {
        case .hello:
            statusImageView.image = UIImage(named: "hello")
        case .shape(let kind):
            statusImageView.image = UIImage(named: kind.name)
        default:
            statusImageView.image = UIImage(named: "confused")
        }
        statusTextView.text = "\(result.pill): \(result.title)"
    }
}
