# Reference
This provides a reference for all of the static methods defined on `ApproovService`. These are available if you import as follows:

```swift
import ApproovAsyncHTTPClient
```

This page lists the methods that most apps use. The [service layer reference](https://github.com/approov/approov-service-ios-swift-asynchttpclient/blob/3.7.0/REFERENCE.md) lists every method in version 3.7.0.

Various methods may throw an `ApproovError` if there is a problem. The enumeration case gives the type of error and the associated value `message` provides a descriptive message. Most error cases represent unrecoverable failures, but if a method throws an `ApproovError.networkingError`, then this indicates the problem was caused by a networking issue, and a user initiated retry should be allowed.

If a method throws an `ApproovError.rejectionError`, then this indicates the problem was that the app failed attestation. An additional associated value `ARC` provides the [Attestation Response Code](https://approov.io/docs/latest/approov-usage-documentation/#attestation-response-code), which could be provided to the user for communication with your app support to determine the reason for failure, without this being revealed to the end user. The associated value `rejectionReasons` provides the [Rejection Reasons](https://approov.io/docs/latest/approov-usage-documentation/#rejection-reasons) if the feature is enabled, providing a comma separated list of reasons why the app attestation was rejected.

## initialize
Initializes the Approov SDK and thus enables the Approov features. The `config` will have been provided in the initial onboarding or email or can be [obtained using the Approov CLI](https://approov.io/docs/latest/approov-usage-documentation/#getting-the-initial-sdk-configuration). This will generate an error if a second attempt is made at initialization with a different `config`.

```swift
public static func initialize(config: String) throws
```

It is possible to pass an empty `config` string to indicate that no initialization is required. Only do this if you are also using a different Approov quickstart in your app (which will use the same underlying Approov SDK) and this will have been initialized first.

## setDevKey
[Sets a development key](https://approov.io/docs/latest/approov-usage-documentation/#using-a-development-key) in order to force an app to be passed. This can be used if the app has to be resigned in a test environment and would thus fail attestation otherwise.

```swift
public static func setDevKey(devKey: String)
```

## setTokenHeader
Sets the name of the header that the Approov token is added on, and an optional `prefix` (such as "`Bearer `"). Set `prefix` to `nil` if it is not required. By default the token is provided on `Approov-Token` with no prefix. This replaces `approovTokenHeaderAndPrefix`, which is deprecated.

```swift
public static func setTokenHeader(header: String, prefix: String?)
```

## setUseApproovStatusIfNoToken
If `shouldUse` is `true`, a request that goes ahead without a token carries the Approov fetch status, such as `NO_NETWORK`, in the token header. The backend can then show why the token is missing.

```swift
public static func setUseApproovStatusIfNoToken(shouldUse: Bool)
```

## bindHeader
Variable that holds the name of a binding header that may be present on requests being made. This is for the [token binding](https://approov.io/docs/latest/approov-usage-documentation/#token-binding) feature. A header should be chosen whose value is unchanging for most requests (such as an Authorization header). If the `bindHeader` is present, then a hash of the header value is included in the issued Approov tokens to bind them to the value. This may then be verified by the backend API integration.

```swift
public static var bindHeader: String
```

## updateRequest
This method is deprecated: use `ApproovHTTPClient`, which protects each redirect as a new request. Adds an Approov token and substitutes header values as defined in `substitutionHeaders` in the headers if present. If no token is added and no substitution is made then the original collection of headers is returned, otherwise a new one is constructed with the updated header values.
 Also substitutes the query parameters defined in substitutionQueryParams in the URL if present. If no substitution is made then the original URL is returned, otherwise a new one is constructed with the revised query parameter values.
If it is not currently possible to fetch an Approov token or secure strings, then ApproovError is thrown.

```swift
public static func updateRequest(url: URL, headers: HTTPHeaders) throws -> (URL, HTTPHeaders)
```

## addSubstitutionHeader
Adds the name of a header which should be subject to [secure strings](https://approov.io/docs/latest/approov-usage-documentation/#secure-strings) substitution. This means that if the `header` is present then the value will be used as a key to look up a secure string value which will be substituted into the header value instead. This allows easy migration to the use of secure strings. A `prefix` may be specified to deal with cases such as the use of "`Bearer `" prefixed before values in an authorization header. Set `prefix` to `nil` if it is not required.

```swift
public static func addSubstitutionHeader(header: String, prefix: String?)
```

## removeSubstitutionHeader
Removes a `header` previously added using `addSubstitutionHeader`.

```swift
public static func removeSubstitutionHeader(header: String)
```

## addSubstitutionQueryParam
Adds a key name for a query parameter that should be subject to secure strings substitution. This means that if the query parameter is present in a URL then the value will be used as a key to look up a secure string value which will be substituted as the query parameter value instead. This allows easy migration to the use of secure strings.

```swift
public static func addSubstitutionQueryParam(key: String)
```

## removeSubstitutionQueryParam
Removes a query parameter key name previously added using `addSubstitutionQueryParam`.

```swift
public static func removeSubstitutionQueryParam(key: String)
```

## addExclusionURLRegex
Adds an exclusion URL regular expression. If a URL for a request matches this regular expression then it will not be subject to any Approov protection.

```swift
public static func addExclusionURLRegex(urlRegex: String)
```

Note that this facility must be used with EXTREME CAUTION due to the impact of dynamic pinning. Pinning may be applied to all domains added using Approov, and updates to the pins are received when an Approov fetch is performed. If you exclude some URLs on domains that are protected with Approov, then these will be protected with Approov pins but without a path to update the pins until a URL is used that is not excluded. Thus you are responsible for ensuring that there is always a possibility of calling a non-excluded URL, or you should make an explicit call to fetchToken if there are persistent pinning failures. Conversely, use of those option may allow a connection to be established before any dynamic pins have been received via Approov, thus potentially opening the channel to a MitM.

## removeExclusionURLRegex
Removes an exclusion URL regular expression previously added using `addExclusionURLRegex`.

```swift
public static func removeExclusionURLRegex(urlRegex: String)
```

## precheck
Performs a precheck to determine if the app will pass attestation. This requires [secure strings](https://approov.io/docs/latest/approov-usage-documentation/#secure-strings) to be enabled for the account, although no strings need to be set up. 

```swift
public static func precheck() throws
```

This throws `ApproovError` if the precheck failed. This will likely require network access so may take some time to complete, and should not be called from the UI thread.

## getDeviceID
Gets the [device ID](https://approov.io/docs/latest/approov-usage-documentation/#extracting-the-device-id) used by Approov to identify the particular device that the SDK is running on. Note that different Approov apps on the same device will return a different ID. Moreover, the ID may be changed by an uninstall and reinstall of the app.

```swift
public static func getDeviceID() -> String?
```

This returns `nil` if Approov is not initialized.

## setDataHashInToken
Directly sets the [token binding](https://approov.io/docs/latest/approov-usage-documentation/#token-binding) hash to be included in subsequently fetched Approov tokens. If the hash is different from any previously set value then this will cause the next token fetch operation to fetch a new token with the correct payload data hash. The hash appears in the `pay` claim of the Approov token as a base64 encoded string of the SHA256 hash of the data. Note that the data is hashed locally and never sent to the Approov cloud service. This is an alternative to using `bindHeader` and you should not use both methods at the same time.

```swift
public static func setDataHashInToken(data: String)
```

## fetchToken
Performs an Approov token fetch for the given `url`. This should be used in situations where it is not possible to use the `updateRequestHeaders` method to add the token. Note that the returned token should NEVER be cached by your app, you should call this function when it is needed.

```swift
public static func fetchToken(url: String) throws -> String
```

This throws `ApproovError` if there was a problem obtaining an Approov token. This may require network access so may take some time to complete, and should not be called from the UI thread.

## getAccountMessageSignature
Gets the [message signature](https://approov.io/docs/latest/approov-usage-documentation/#message-signing) for the given `message`. This is returned as a base64 encoded signature. This feature uses an account specific message signing key that is transmitted to the SDK after a successful fetch if the facility is enabled for the account. Note that if the attestation failed then the signing key provided is actually random so that the signature will be incorrect. An Approov token should always be included in the message being signed and sent alongside this signature to prevent replay attacks.

```swift
public static func getAccountMessageSignature(message: String) -> String?
```

This returns `nil` if there was a problem obtaining a signature. It replaces `getMessageSignature`, which is deprecated. `getInstallMessageSignature(message:)` gives the signature made with the key of this app install.

## fetchSecureString
Fetches a [secure string](https://approov.io/docs/latest/approov-usage-documentation/#secure-strings) with the given `key` if `newDef` is `nil`. Returns `nil` if the `key` secure string is not defined. If `newDef` is not `nil` then a secure string for the particular app instance may be defined. In this case the new value is returned as the secure string. Use of an empty string for `newDef` removes the string entry. Note that the returned string should NEVER be cached by your app, you should call this function when it is needed.

```swift
public static func fetchSecureString(key: String, newDef: String?) throws -> String?
```

This throws `ApproovError` if there was a problem obtaining the secure string. This may require network access so may take some time to complete, and should not be called from the UI thread.

## fetchCustomJWT
Fetches a [custom JWT](https://approov.io/docs/latest/approov-usage-documentation/#custom-jwts) with the given marshaled JSON `payload`.

```swift
public static func fetchCustomJWT(payload: String) throws -> String
```

This throws `ApproovError` if there was a problem obtaining the custom JWT. This may require network access so may take some time to complete, and should not be called from the UI thread.
