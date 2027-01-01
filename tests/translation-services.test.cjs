const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const vm = require("node:vm");

const sourcePath = path.join(__dirname, "../contents/ui/TranslationServices.js");
const source = fs.readFileSync(sourcePath, "utf8").replace(/^\.pragma library\s*/, "");
const context = vm.createContext({});
vm.runInContext(
    `${source}\nglobalThis.translationServicesApi = { googleLanguageCode, myMemoryLanguageCode, deepLLanguageCode, deepLEndpoint, parseGooglePublicResponse, translateGooglePublic, translateGoogle, translateMyMemory, translateDeepL };`,
    context
);
const services = context.translationServicesApi;

function createMockXhrFactory(handler) {
    const calls = [];
    const createXhr = () => {
        const record = { method: null, url: null, headers: {}, body: null };
        const xhr = {
            readyState: 0,
            status: 0,
            responseText: "",
            open(method, url) {
                record.method = method;
                record.url = url;
            },
            setRequestHeader(name, value) {
                record.headers[name] = value;
            },
            send(body) {
                record.body = body;
                calls.push(record);
                const reply = handler(record, calls.length);
                if (reply.networkError) {
                    if (typeof xhr.onerror === "function") {
                        xhr.onerror();
                    }
                    return;
                }
                xhr.readyState = 4;
                xhr.status = reply.status;
                xhr.responseText = reply.responseText ?? "";
                if (typeof xhr.onreadystatechange === "function") {
                    xhr.onreadystatechange();
                }
            }
        };
        return xhr;
    };
    return { createXhr, calls };
}

test("maps all supported languages to ISO/regional codes for Google, MyMemory, and DeepL", () => {
    assert.equal(services.googleLanguageCode("English"), "en");
    assert.equal(services.googleLanguageCode("Japanese"), "ja");
    assert.equal(services.googleLanguageCode("Chinese (Mandarin)"), "zh-CN");
    assert.equal(services.googleLanguageCode("Chinese (Cantonese)"), "zh-TW");
    assert.equal(services.googleLanguageCode("Portuguese (Brazil)"), "pt");

    assert.equal(services.myMemoryLanguageCode("Portuguese (Brazil)"), "pt-BR");
    assert.equal(services.myMemoryLanguageCode("English"), "en");

    assert.equal(services.deepLLanguageCode("English", false), "EN");
    assert.equal(services.deepLLanguageCode("English", true), "EN-US");
    assert.equal(services.deepLLanguageCode("Portuguese (Brazil)", false), "PT");
    assert.equal(services.deepLLanguageCode("Portuguese (Brazil)", true), "PT-BR");
    assert.equal(services.deepLLanguageCode("Chinese (Mandarin)", false), "ZH");
    assert.equal(services.deepLLanguageCode("Chinese (Mandarin)", true), "ZH-HANS");
    assert.equal(services.deepLLanguageCode("Chinese (Cantonese)", true), "ZH-HANT");
});

test("Google without API key uses key-less public gtx endpoint and joins multi-segment responses", () => {
    const mock = createMockXhrFactory(() => ({
        status: 200,
        responseText: JSON.stringify([
            [
                ["Olá mundo. ", "Hello world. ", null, null, 1],
                ["Como você está?", "How are you?", null, null, 1]
            ],
            null,
            "en"
        ])
    }));

    let output = null;
    let okFlag = null;
    services.translateGoogle(
        "Hello world. How are you?",
        "English",
        "Portuguese (Brazil)",
        "",
        { createXhr: mock.createXhr },
        (res, ok) => { output = res; okFlag = ok; }
    );

    assert.equal(output, "Olá mundo. Como você está?");
    assert.equal(okFlag, true);
    assert.equal(mock.calls.length, 1);
    assert.equal(mock.calls[0].method, "GET");
    assert.match(mock.calls[0].url, /^https:\/\/translate\.googleapis\.com\/translate_a\/single\?client=gtx/);
    assert.match(mock.calls[0].url, /sl=en&tl=pt&dt=t/);
});

test("Google with API key uses Cloud v2 and falls back to public gtx on 403/429", () => {
    const mock = createMockXhrFactory((req, callIndex) => {
        if (callIndex === 1) {
            return { status: 403, responseText: "{}" };
        }
        return {
            status: 200,
            responseText: JSON.stringify([[["Bom dia", "Good morning"]]])
        };
    });

    let output = null;
    services.translateGoogle(
        "Good morning",
        "English",
        "Portuguese (Brazil)",
        "fake-cloud-key",
        { createXhr: mock.createXhr, fallbackToPublic: true },
        (res) => { output = res; }
    );

    assert.equal(output, "Bom dia");
    assert.equal(mock.calls.length, 2);
    assert.equal(mock.calls[0].method, "POST");
    assert.match(mock.calls[0].url, /^https:\/\/translation\.googleapis\.com\/language\/translate\/v2\?key=fake-cloud-key$/);
    const body = JSON.parse(mock.calls[0].body);
    assert.equal(body.source, "en");
    assert.equal(body.target, "pt");
    assert.equal(mock.calls[1].method, "GET");
    assert.match(mock.calls[1].url, /translate_a\/single\?client=gtx/);
});

test("Google with valid API key returns official v2 response without fallback", () => {
    const mock = createMockXhrFactory(() => ({
        status: 200,
        responseText: JSON.stringify({
            data: { translations: [{ translatedText: "こんにちは" }] }
        })
    }));

    let output = null;
    services.translateGoogle(
        "Hello",
        "English",
        "Japanese",
        "valid-key",
        { createXhr: mock.createXhr },
        (res) => { output = res; }
    );

    assert.equal(output, "こんにちは");
    assert.equal(mock.calls.length, 1);
});

test("Google public endpoint surfaces a clear message when Google returns an HTML block page", () => {
    const mock = createMockXhrFactory(() => ({
        status: 200,
        responseText: "<html><head><title>Sorry...</title></head><body>automated queries</body></html>"
    }));

    let output = null;
    let okFlag = null;
    services.translateGoogle(
        "Hello",
        "English",
        "Portuguese (Brazil)",
        "",
        { createXhr: mock.createXhr },
        (res, ok) => { output = res; okFlag = ok; }
    );

    assert.match(output, /blocked automated requests/i);
    assert.equal(okFlag, false);
});

test("MyMemory translates without key, appends optional email, and handles quota/error responses", () => {
    const mock = createMockXhrFactory(() => ({
        status: 200,
        responseText: JSON.stringify({
            responseData: { translatedText: "Olá mundo" },
            quotaFinished: false,
            responseStatus: 200,
            responseDetails: ""
        })
    }));

    let output = null;
    let okFlag = null;
    services.translateMyMemory(
        "Hello world",
        "English",
        "Portuguese (Brazil)",
        "user@example.com",
        { createXhr: mock.createXhr },
        (res, ok) => { output = res; okFlag = ok; }
    );

    assert.equal(output, "Olá mundo");
    assert.equal(okFlag, true);
    assert.equal(mock.calls.length, 1);
    assert.equal(mock.calls[0].method, "GET");
    assert.match(mock.calls[0].url, /^https:\/\/api\.mymemory\.translated\.net\/get\?/);
    assert.match(mock.calls[0].url, /langpair=en%7Cpt-BR/);
    assert.match(mock.calls[0].url, /de=user%40example\.com/);

    // Identical language returns text directly without network call
    const noNet = createMockXhrFactory(() => { throw new Error("should not call XHR"); });
    let sameOut = null;
    services.translateMyMemory("Hello", "English", "English", "", { createXhr: noNet.createXhr }, (res) => { sameOut = res; });
    assert.equal(sameOut, "Hello");
    assert.equal(noNet.calls.length, 0);

    // Quota / responseStatus error inside HTTP 200 payload
    const quotaMock = createMockXhrFactory(() => ({
        status: 200,
        responseText: JSON.stringify({
            responseData: { translatedText: "" },
            quotaFinished: true,
            responseStatus: 429,
            responseDetails: "MYMEMORY WARNING: YOU USED ALL AVAILABLE FREE TRANSLATIONS FOR TODAY."
        })
    }));
    let quotaOut = null;
    let quotaOk = null;
    services.translateMyMemory("Hello", "English", "Spanish", "", { createXhr: quotaMock.createXhr }, (res, ok) => { quotaOut = res; quotaOk = ok; });
    assert.match(quotaOut, /MYMEMORY WARNING/i);
    assert.equal(quotaOk, false);
});

test("DeepL auto-detects Free (:fx) vs Pro endpoints, sets auth header, and handles errors", () => {
    assert.equal(services.deepLEndpoint("abc-123:fx"), "https://api-free.deepl.com/v2/translate");
    assert.equal(services.deepLEndpoint("abc-123-pro"), "https://api.deepl.com/v2/translate");

    // Missing key
    let missingOut = null;
    let missingOk = null;
    services.translateDeepL("Hello", "English", "Portuguese (Brazil)", "   ", null, (res, ok) => { missingOut = res; missingOk = ok; });
    assert.match(missingOut, /DeepL API key not set/i);
    assert.equal(missingOk, false);

    // Free key success
    const freeMock = createMockXhrFactory(() => ({
        status: 200,
        responseText: JSON.stringify({
            translations: [{ detected_source_language: "EN", text: "Olá, mundo!" }]
        })
    }));
    let freeOut = null;
    let freeOk = null;
    services.translateDeepL(
        "Hello, world!",
        "English",
        "Portuguese (Brazil)",
        "my-free-key:fx",
        { createXhr: freeMock.createXhr },
        (res, ok) => { freeOut = res; freeOk = ok; }
    );
    assert.equal(freeOut, "Olá, mundo!");
    assert.equal(freeOk, true);
    assert.equal(freeMock.calls.length, 1);
    assert.equal(freeMock.calls[0].url, "https://api-free.deepl.com/v2/translate");
    assert.equal(freeMock.calls[0].headers["Authorization"], "DeepL-Auth-Key my-free-key:fx");
    const sent = JSON.parse(freeMock.calls[0].body);
    assert.deepEqual(sent, { text: ["Hello, world!"], source_lang: "EN", target_lang: "PT-BR" });

    // Pro key quota error (HTTP 456)
    const quotaMock = createMockXhrFactory(() => ({ status: 456, responseText: "" }));
    let quotaOut = null;
    let quotaOk = null;
    services.translateDeepL(
        "Olá",
        "Portuguese (Brazil)",
        "English",
        "my-pro-key",
        { createXhr: quotaMock.createXhr },
        (res, ok) => { quotaOut = res; quotaOk = ok; }
    );
    assert.equal(quotaMock.calls[0].url, "https://api.deepl.com/v2/translate");
    assert.match(quotaOut, /quota exceeded/i);
    assert.equal(quotaOk, false);
});
