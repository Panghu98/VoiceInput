import Foundation
import VoiceInputCore

func testManualModels(_ tests: inout TestHarness) throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("VoiceInputManualModels.\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let store = LocalModelConfigurationStore(fileURL: root.appendingPathComponent("config.json"))
    let llm = RewriteModel(modelID: "org/custom-model:latest")
    let asr = ASRModel(modelID: "custom-realtime-v2", protocolKind: .qwenRealtime)
    let config = LocalModelConfiguration(
        asr: .init(model: asr, baseURL: "wss://speech.example.test/proxy/live?region=test", apiKey: "synthetic-asr"),
        rewrite: .init(model: llm, baseURL: "https://llm.example.test/v1/", apiKey: "synthetic-llm", systemPrompt: "固定测试提示词")
    )
    try store.save(config)
    let imported = try store.decodeImport(data: Data(store.savedConfigurationJSON().utf8))
    let reloaded = try store.load()
    tests.check(reloaded == config && imported == config, "UT-MANUAL-01 自定义模型及协议保存重载和导入导出一致")
    let object = try JSONSerialization.jsonObject(with: Data(store.savedConfigurationJSON().utf8)) as! [String: Any]
    tests.check((object["asr"] as? [String: Any])?["protocol"] as? String == "qwenRealtime", "UT-MANUAL-02 自定义ASR明确保存协议")
    tests.check((object["rewrite"] as? [String: Any])?["model"] as? String == llm.rawValue, "UT-MANUAL-03 自定义LLM沿用字符串格式")
    var missingProtocol = object
    var missingASR = object["asr"] as! [String: Any]
    missingASR.removeValue(forKey: "protocol"); missingProtocol["asr"] = missingASR
    do {
        _ = try store.decodeImport(data: JSONSerialization.data(withJSONObject: missingProtocol))
        tests.check(false, "UT-MANUAL-04 未知ASR不能猜测协议")
    } catch {
        tests.check(error as? LocalModelConfigurationError == .missingASRProtocol, "UT-MANUAL-04 未知ASR缺协议拒绝并提示")
    }
    let legacyData = try JSONEncoder().encode(LocalModelConfiguration.default)
    let legacy = try store.decodeImport(data: legacyData)
    tests.check(legacy.asr.model == .qwen3ASRFlashRealtime && legacy.rewrite.model == .doubaoSeed20Mini,
                "UT-MANUAL-05 旧配置推断原ASR协议，已知模型不变")
    let request = try ModelValidationRequestBuilder.asrRequest(baseURL: config.asr.baseURL, model: asr, apiKey: config.asr.apiKey)
    let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!.queryItems!
    tests.check(request.url?.path == "/proxy/live" && query.contains(.init(name: "model", value: asr.rawValue)) && query.contains(.init(name: "region", value: "test")),
                "UT-MANUAL-06 千问兼容地址保留路径查询且传递自定义code")
    let doubao = ASRModel(modelID: "custom.resource.duration", protocolKind: .doubaoBigModel)
    let doubaoRequest = try ModelValidationRequestBuilder.asrRequest(baseURL: "wss://speech.example.test/gateway", model: doubao, apiKey: "synthetic")
    tests.check(doubaoRequest.value(forHTTPHeaderField: "X-Api-Resource-Id") == doubao.rawValue && doubaoRequest.value(forHTTPHeaderField: "Authorization") == nil,
                "UT-MANUAL-07 豆包兼容资源code及鉴权按所选协议")
    let validation = try ModelValidationRequestBuilder.rewriteRequest(baseURL: config.rewrite.baseURL, model: llm, apiKey: config.rewrite.apiKey)
    let validationBody = try JSONSerialization.jsonObject(with: validation.httpBody!) as! [String: Any]
    tests.check(validationBody["model"] as? String == llm.rawValue && validation.value(forHTTPHeaderField: "Authorization") == "Bearer synthetic-llm", "UT-MANUAL-08 连接验证传递真实自定义code和密钥")
    let actual = try RewriteRequestBuilder.request(baseURL: "https://llm.example.test/v1/chat/completions/", model: llm, apiKey: "synthetic", rawText: "固定测试", writingMode: .rewrite, grammarValidationEnabled: true, dictionaryWords: [])
    let body = try JSONSerialization.jsonObject(with: actual.httpBody!) as! [String: Any]
    tests.check(actual.url?.path == "/v1/chat/completions" && validation.url?.path == "/v1/chat/completions", "UT-MANUAL-09 完整地址和BaseURL不重复拼接")
    tests.check(Set(body.keys) == ["model", "messages", "stream"] && Set(validationBody.keys) == ["model", "messages", "stream"], "UT-MANUAL-10 通用请求不强制厂商或可选参数")
    tests.check(RewriteModel(rawValue: "vendor/unknown:1") != nil && RewriteModel(rawValue: " ") == nil && RewriteModel(rawValue: "bad\ncode") == nil, "UT-MANUAL-11 有效自定义code接受，空值和内部空白拒绝")
    for bad in ["", " ", "bad code", "bad\ncode"] {
        var invalid = config; invalid.rewrite.model = RewriteModel(modelID: bad)
        do { try store.save(invalid); tests.check(false, "UT-MANUAL-12 非法模型不可保存") }
        catch {
            let retained = try store.load()
            tests.check(retained == config, "UT-MANUAL-12 非法模型不覆盖旧配置")
        }
    }
    for host in ["localhost", "127.0.0.1", "[::1]"] {
        tests.check(ModelEndpointConfiguration.isValidBaseURL("http://\(host):8779/v1", for: .rewrite)
                    && ModelEndpointConfiguration.isValidBaseURL("ws://\(host):8779/live", for: .asr), "UT-MANUAL-13 本机服务可使用HTTP和WS")
    }
    tests.check(!ModelEndpointConfiguration.isValidBaseURL("http://remote.example.test/v1", for: .rewrite)
                && !ModelEndpointConfiguration.isValidBaseURL("wss://llm.example.test/v1", for: .rewrite)
                && !ModelEndpointConfiguration.isValidBaseURL("https://key@llm.example.test/v1", for: .rewrite), "UT-MANUAL-14 地址校验覆盖协议和内嵌凭证")
    let attributes = try FileManager.default.attributesOfItem(atPath: store.fileURL.path)
    tests.check((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600, "UT-MANUAL-15 自定义配置文件保持0600")
    for value in [asr, doubao, ASRModel.qwen3ASRFlashRealtime] {
        let decoded = try JSONDecoder().decode(ASRModel.self, from: JSONEncoder().encode(value))
        tests.check(decoded == value, "UT-MANUAL-16 ASR值自身序列化保留模型及协议")
    }
    var customDoubao = config
    customDoubao.asr.model = doubao
    try store.save(customDoubao)
    let reloadedDoubao = try store.load()
    tests.check(reloadedDoubao == customDoubao, "UT-MANUAL-17 豆包兼容自定义资源和协议保存重开一致")
    for preset in RewriteModel.allCases {
        let gatewayRequest = try RewriteRequestBuilder.request(baseURL: "https://gateway.example.test/v1", model: preset, apiKey: "synthetic", rawText: "固定测试", writingMode: .rewrite, grammarValidationEnabled: true, dictionaryWords: [])
        let gatewayValidation = try ModelValidationRequestBuilder.rewriteRequest(baseURL: "https://gateway.example.test/v1", model: preset, apiKey: "synthetic")
        let requestBody = try JSONSerialization.jsonObject(with: gatewayRequest.httpBody!) as! [String: Any]
        let validationBody = try JSONSerialization.jsonObject(with: gatewayValidation.httpBody!) as! [String: Any]
        tests.check(Set(requestBody.keys) == ["model", "messages", "stream"] && Set(validationBody.keys) == ["model", "messages", "stream"], "UT-MANUAL-18 内置code经第三方网关也使用通用字段")
    }
    let otherProtocol = ASRModel(modelID: ASRModel.doubaoSeedASRRealtime.rawValue, protocolKind: .qwenRealtime)
    tests.check(otherProtocol != .doubaoSeedASRRealtime, "UT-MANUAL-19 同code更换协议必须识别为配置变更")
    tests.check(!otherProtocol.isPreset, "UT-MANUAL-20 code相同但协议不同不能误认内置模型")
    let protocolRoundTrip = try JSONDecoder().decode(ASRModel.self, from: JSONEncoder().encode(otherProtocol))
    tests.check(protocolRoundTrip.protocolKind == .qwenRealtime, "UT-MANUAL-21 同code的显式协议序列化不可丢失")
}
