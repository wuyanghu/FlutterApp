import SwiftUI
import CommonCrypto

// MARK: - 加密配置
struct CryptoConfig {
    static let packageName = "com.mexico.universal"
    static let apiKey = "Uh5EzhZoHtUpqSAB"
    static let tokenKey = "uxgfzPDMcK35Bwr2V8o0lYe6RKbYQxvt"
    static let encryptName = "SLGPRUTO"
    static let headName = "JOGGHXW"
    static let alias = "wuniversal"
    static let apiVersion = "1.0.0"
    static let baseURL = "http://101.132.90.7:10018"
}

// MARK: - AES 工具 (Common Crypto)
enum AESUtil {
    enum CryptoError: Error, LocalizedError {
        case invalidKey
        case encryptFailed(UInt32)
        case invalidBase64
        case decryptFailed(UInt32)

        var errorDescription: String? {
            switch self {
            case .invalidKey: return "密钥无效"
            case .encryptFailed(let status): return "加密失败 (status: \(status))"
            case .invalidBase64: return "Base64 解码失败"
            case .decryptFailed(let status): return "解密失败 (status: \(status))"
            }
        }
    }

    private static func crypt(operation: CCOperation, data: Data, key: String) throws -> Data {
        let keyData = [UInt8](key.utf8)
        let keyLength = keyData.count

        guard keyLength == kCCKeySizeAES128 || keyLength == kCCKeySizeAES256 else {
            throw CryptoError.invalidKey
        }

        let ivData = [UInt8](keyData.prefix(kCCBlockSizeAES128))
        let inputData = [UInt8](data)
        let bufferSize = inputData.count + kCCBlockSizeAES128
        var buffer = [UInt8](repeating: 0, count: bufferSize)
        var numBytesProcessed: size_t = 0

        let status = CCCrypt(
            operation,
            CCAlgorithm(kCCAlgorithmAES),
            CCOptions(kCCOptionPKCS7Padding),
            keyData, keyLength,
            ivData,
            inputData, inputData.count,
            &buffer, bufferSize,
            &numBytesProcessed
        )

        guard status == kCCSuccess else {
            if operation == kCCEncrypt {
                throw CryptoError.encryptFailed(UInt32(status))
            } else {
                throw CryptoError.decryptFailed(UInt32(status))
            }
        }

        return Data(bytes: buffer, count: numBytesProcessed)
    }

    static func encrypt(_ string: String, key: String) throws -> String {
        guard let data = string.data(using: .utf8) else {
            throw CryptoError.encryptFailed(999)
        }
        let encrypted = try crypt(operation: CCOperation(kCCEncrypt), data: data, key: key)
        return encrypted.base64EncodedString()
    }

    static func decrypt(_ base64String: String, key: String) throws -> String {
        guard let data = Data(base64Encoded: base64String) else {
            throw CryptoError.invalidBase64
        }
        let decrypted = try crypt(operation: CCOperation(kCCDecrypt), data: data, key: key)
        guard let result = String(data: decrypted, encoding: .utf8) else {
            throw CryptoError.decryptFailed(999)
        }
        return result
    }
}

// MARK: - API 服务
enum APIService {
    static func sendVerifyCode(mobile: String, type: String) async throws -> String {
        let tokenJson = buildTokenJSON()
        let tokenEncrypted = try AESUtil.encrypt(tokenJson, key: CryptoConfig.tokenKey)

        let paramsJson = buildParamsJSON(mobile: mobile, type: type)
        let paramsEncrypted = try AESUtil.encrypt(paramsJson, key: CryptoConfig.apiKey)

        let url = URL(string: "\(CryptoConfig.baseURL)/auth/v3.1/user/sendVerifiyCode")!
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.allHTTPHeaderFields = [
            "packageName": CryptoConfig.alias,
            CryptoConfig.headName: tokenEncrypted,
        ]
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let encoded = paramsEncrypted.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? paramsEncrypted
        request.httpBody = "\(CryptoConfig.encryptName)=\(encoded)".data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        let httpStatus = (response as? HTTPURLResponse)?.statusCode ?? 0

        guard let rawResponse = String(data: data, encoding: .utf8) else {
            throw URLError(.badServerResponse)
        }

        var debug = "══════ 请求信息 ══════\n"
        debug += "URL: \(url.absoluteString)\nMethod: POST\n\n"
        debug += "── Headers ──\n"
        debug += "packageName: \(CryptoConfig.alias)\n"
        debug += "\(CryptoConfig.headName): \(tokenEncrypted)\n\n"
        debug += "── Body (加密前) ──\n\(paramsJson)\n\n"
        debug += "── Body (加密后) ──\n\(CryptoConfig.encryptName)=\(encoded)\n\n"
        debug += "══════ 响应 (HTTP \(httpStatus)) ══════\n"
        debug += "── 原始 (加密) ──\n\(rawResponse)\n\n"

        let decrypted = try AESUtil.decrypt(rawResponse, key: CryptoConfig.apiKey)
        debug += "── 解密后 ──\n"
        debug += prettyPrint(decrypted) ?? decrypted

        return debug
    }

    private static func buildTokenJSON() -> String {
        let token: [String: String] = [
            "sourceChannel": "",
            "packageName": CryptoConfig.packageName,
            "version": CryptoConfig.apiVersion,
            "adid": "",
            "idfa": "",
            "idfv": UIDevice.current.identifierForVendor?.uuidString ?? "",
            "userId": "",
            "uuId": "",
        ]
        if let data = try? JSONSerialization.data(withJSONObject: token, options: []),
           let json = String(data: data, encoding: .utf8) {
            return json
        }
        return ""
    }

    private static func buildParamsJSON(mobile: String, type: String) -> String {
        return "{\"type\":\"\(type)\",\"mobile\":\"\(mobile)\"}"
    }

    private static func prettyPrint(_ json: String) -> String? {
        guard let data = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data),
              let pretty = try? JSONSerialization.data(withJSONObject: obj, options: .prettyPrinted),
              let str = String(data: pretty, encoding: .utf8) else { return nil }
        return str
    }
}

// MARK: - 视图
struct EncryptedAPIDemoView: View {
    @State private var output = ""
    @State private var isLoading = false

    var body: some View {
        VStack(spacing: 16) {
            ScrollView {
                Text(output)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .textSelection(.enabled)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.gray.opacity(0.3))
            )

            Button {
                sendRequest()
            } label: {
                Text("发送验证码请求")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(isLoading ? Color.gray : Color.blue)
                    .cornerRadius(10)
            }
            .disabled(isLoading)
        }
        .padding()
        .overlay {
            if isLoading {
                ProgressView()
                    .scaleEffect(1.5)
            }
        }
        .navigationTitle("加密接口 Demo")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func sendRequest() {
        output = "构建请求中..."
        isLoading = true

        Task {
            do {
                let result = try await APIService.sendVerifyCode(mobile: "8186008872", type: "text")
                output = result
            } catch {
                output += "\n══════ 请求失败 ══════\n\(error.localizedDescription)"
            }
            isLoading = false
        }
    }
}

#Preview {
    NavigationStack {
        EncryptedAPIDemoView()
    }
}
