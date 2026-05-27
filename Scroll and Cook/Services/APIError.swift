//
//  APIError.swift
//  Scroll and Cook
//

import Foundation

enum APIError: Error, LocalizedError {
    case missingAPIKey
    case invalidResponse(statusCode: Int, body: String?)
    case decoding(Error)
    case emptyContent
    case network(Error)
    case linkUnreachable(URL)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return AppLocalization.string("error.api.missingKey")
        case .invalidResponse(let code, let body):
            if let body, !body.isEmpty {
                return AppLocalization.format("error.api.invalidResponseBody %lld %@", code, body)
            }
            return AppLocalization.format("error.api.invalidResponse %lld", code)
        case .decoding(let error):
            return AppLocalization.format("error.api.decoding %@", error.localizedDescription)
        case .emptyContent:
            return AppLocalization.string("error.api.emptyContent")
        case .network(let error):
            return AppLocalization.format("error.api.network %@", error.localizedDescription)
        case .linkUnreachable(let url):
            return AppLocalization.format("error.api.linkUnreachable %@", url.absoluteString)
        }
    }
}
