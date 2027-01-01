const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const vm = require("node:vm");

const sourcePath = path.join(__dirname, "../contents/ui/OfflineDictionary.js");
const source = fs.readFileSync(sourcePath, "utf8").replace(/^\.pragma library\s*/, "");
const context = vm.createContext({});
vm.runInContext(
    `${source}\nglobalThis.offlineDictionaryApi = { supportedLanguages, dictionaryUrl, parseCache, parseDictionary, listDownloadedDictionaries, requiredDictionaries, downloadPair, translate };`,
    context
);
const offlineDictionary = context.offlineDictionaryApi;

test("translates dictionary matches while preserving punctuation and unknown words", () => {
    const result = offlineDictionary.translate(
        "The cat, unknown house!",
        "English",
        "Spanish",
        { "en-es": "the el\ncat gato\nhouse casa\n" }
    );

    assert.equal(result.ok, true);
    assert.equal(result.text, "El gato, unknown casa!");
});

test("supports Portuguese (Brazil) directly with European languages and via English for Japanese", () => {
    const directPlan = offlineDictionary.requiredDictionaries("English", "Portuguese (Brazil)");
    assert.equal(directPlan.ok, true);
    assert.deepEqual(Array.from(directPlan.names), ["en-pt"]);

    const euroPlan = offlineDictionary.requiredDictionaries("Spanish", "Portuguese (Brazil)");
    assert.equal(euroPlan.ok, true);
    assert.deepEqual(Array.from(euroPlan.names), ["es-pt"]);

    const pivotPlan = offlineDictionary.requiredDictionaries("Portuguese (Brazil)", "Japanese");
    assert.equal(pivotPlan.ok, true);
    assert.deepEqual(Array.from(pivotPlan.names), ["pt-en", "en-ja"]);

    const translated = offlineDictionary.translate(
        "Good house!",
        "English",
        "Portuguese (Brazil)",
        { "en-pt": "good bom\nhouse casa\n" }
    );
    assert.equal(translated.ok, true);
    assert.equal(translated.text, "Bom casa!");
});

test("uses the longest Japanese match and pivots through English", () => {
    const result = offlineDictionary.translate(
        "日本語日本。",
        "Japanese",
        "French",
        {
            "ja-en": "日本 japan\n日本語 japanese\n",
            "en-fr": "japan japon\njapanese japonais\n"
        }
    );

    assert.equal(result.ok, true);
    assert.equal(result.text, "japonaisjapon。");
});

test("reports missing dictionaries instead of pretending to translate", () => {
    const result = offlineDictionary.translate(
        "hello",
        "English",
        "German",
        {}
    );

    assert.equal(result.ok, false);
    assert.match(result.error, /not downloaded/i);
});

test("uses English as the bridge when a direct pair is unavailable", () => {
    const plan = offlineDictionary.requiredDictionaries("Russian", "Italian");

    assert.equal(plan.ok, true);
    assert.equal(plan.names.join(","), "ru-en,en-it");
});

test("rejects the Mandarin and Cantonese distinction the data cannot provide", () => {
    const result = offlineDictionary.translate(
        "你好",
        "Chinese (Mandarin)",
        "Chinese (Cantonese)",
        {}
    );

    assert.equal(result.ok, false);
    assert.match(result.error, /does not distinguish Mandarin from Cantonese/i);
});

test("accepts the downloaded MUSE tab-separated dictionary format", () => {
    const result = offlineDictionary.parseDictionary("日本\tjapan\n学校\tschool\n");

    assert.equal(result.ok, true);
    assert.equal(result.count, 2);
    assert.equal(result.entries["日本"], "japan");
});

test("lists downloaded dictionaries and recovers from invalid cache JSON on download", () => {
    assert.deepEqual(
        Array.from(offlineDictionary.listDownloadedDictionaries(JSON.stringify({ "pt-en": "casa house\n", "en-pt": "house casa\n" }))),
        ["en-pt", "pt-en"]
    );
    assert.deepEqual(Array.from(offlineDictionary.listDownloadedDictionaries("not-json")), []);

    const requestedUrls = [];
    let completion = null;
    offlineDictionary.downloadPair(
        "English",
        "Portuguese (Brazil)",
        "corrupted-json",
        {
            bidirectional: true,
            minEntries: 2,
            createXhr: () => ({
                open(method, url) {
                    this.url = url;
                    requestedUrls.push(url);
                },
                send() {
                    this.readyState = 4;
                    this.status = 200;
                    this.responseText = this.url.includes("en-pt")
                        ? "house casa\ncat gato\n"
                        : "casa house\ngato cat\n";
                    this.onreadystatechange();
                }
            })
        },
        {
            onComplete(result) {
                completion = result;
            }
        }
    );

    assert.equal(completion.ok, true);
    assert.equal(completion.alreadyDownloaded, false);
    assert.deepEqual(Array.from(completion.downloadedNames), ["en-pt", "pt-en"]);
    assert.equal(requestedUrls.length, 2);
    assert.deepEqual(Array.from(offlineDictionary.listDownloadedDictionaries(completion.cacheJson)), ["en-pt", "pt-en"]);
});

test("handles HTTP download errors without corrupting existing cache", () => {
    let completion = null;
    offlineDictionary.downloadPair(
        "English",
        "German",
        "{}",
        {
            bidirectional: false,
            minEntries: 1,
            createXhr: () => ({
                open() {},
                send() {
                    this.readyState = 4;
                    this.status = 503;
                    this.responseText = "";
                    this.onreadystatechange();
                }
            })
        },
        {
            onComplete(result) {
                completion = result;
            }
        }
    );

    assert.equal(completion.ok, false);
    assert.match(completion.message, /HTTP 503/);
});

test("prefers non-identical translations over self-mapped MUSE entries and reports match counts", () => {
    const dict = {
        "en-pt": "hello\tolá\nworld\tworld\nworld\tmundo\nradio\tradio\n"
    };

    const fullMatch = offlineDictionary.translate("Hello world!", "English", "Portuguese (Brazil)", dict);
    assert.equal(fullMatch.ok, true);
    assert.equal(fullMatch.text, "Olá mundo!");
    assert.equal(fullMatch.matchedWords, 2);
    assert.equal(fullMatch.totalWords, 2);

    const noMatch = offlineDictionary.translate("hellow", "English", "Portuguese (Brazil)", dict);
    assert.equal(noMatch.ok, true);
    assert.equal(noMatch.text, "hellow");
    assert.equal(noMatch.matchedWords, 0);
    assert.equal(noMatch.totalWords, 1);

    const identicalOnly = offlineDictionary.translate("radio", "English", "Portuguese (Brazil)", dict);
    assert.equal(identicalOnly.ok, true);
    assert.equal(identicalOnly.text, "radio");
    assert.equal(identicalOnly.matchedWords, 1);
});
