#include "napi/native_api.h"
#include <string>
#include <vector>

static const unsigned char OBFUSCATION_KEY[] = {
    0x4D, 0x6F, 0x6D, 0x65, 0x6E, 0x74, 0x5F, 0x53,
    0x65, 0x63, 0x72, 0x65, 0x74, 0x4B, 0x65, 0x79,
    0x5F, 0x32, 0x30, 0x32, 0x35, 0x5F, 0x48, 0x61,
    0x72, 0x6D, 0x6F, 0x6E, 0x79, 0x4F, 0x53, 0x21
};
static const size_t KEY_LEN = sizeof(OBFUSCATION_KEY) / sizeof(OBFUSCATION_KEY[0]);

static const char BASE64_CHARS[] =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

static bool ReadUtf8Arg(napi_env env, napi_value value, std::string& output) {
    size_t strLen = 0;
    if (napi_get_value_string_utf8(env, value, nullptr, 0, &strLen) != napi_ok) {
        output.clear();
        return false;
    }

    std::vector<char> buffer(strLen + 1, '\0');
    size_t copied = 0;
    if (napi_get_value_string_utf8(env, value, buffer.data(), buffer.size(), &copied) != napi_ok) {
        output.clear();
        return false;
    }

    output.assign(buffer.data(), copied);
    return true;
}

static napi_value CreateStringResult(napi_env env, const std::string& value) {
    napi_value result;
    napi_create_string_utf8(env, value.c_str(), value.length(), &result);
    return result;
}

static napi_value CreateBooleanResult(napi_env env, bool value) {
    napi_value result;
    napi_get_boolean(env, value, &result);
    return result;
}

static std::string base64Encode(const std::vector<unsigned char>& data) {
    std::string result;
    int i = 0;
    int j = 0;
    unsigned char charArray3[3];
    unsigned char charArray4[4];
    size_t len = data.size();
    size_t pos = 0;

    while (len--) {
        charArray3[i++] = data[pos++];
        if (i == 3) {
            charArray4[0] = (charArray3[0] & 0xfc) >> 2;
            charArray4[1] = ((charArray3[0] & 0x03) << 4) + ((charArray3[1] & 0xf0) >> 4);
            charArray4[2] = ((charArray3[1] & 0x0f) << 2) + ((charArray3[2] & 0xc0) >> 6);
            charArray4[3] = charArray3[2] & 0x3f;
            for (i = 0; i < 4; i++) {
                result += BASE64_CHARS[charArray4[i]];
            }
            i = 0;
        }
    }

    if (i) {
        for (j = i; j < 3; j++) {
            charArray3[j] = '\0';
        }
        charArray4[0] = (charArray3[0] & 0xfc) >> 2;
        charArray4[1] = ((charArray3[0] & 0x03) << 4) + ((charArray3[1] & 0xf0) >> 4);
        charArray4[2] = ((charArray3[1] & 0x0f) << 2) + ((charArray3[2] & 0xc0) >> 6);
        charArray4[3] = charArray3[2] & 0x3f;
        for (j = 0; j < i + 1; j++) {
            result += BASE64_CHARS[charArray4[j]];
        }
        while (i++ < 3) {
            result += '=';
        }
    }

    return result;
}

static std::vector<unsigned char> base64Decode(const std::string& encoded) {
    std::vector<unsigned char> result;
    int i = 0;
    int j = 0;
    unsigned char charArray3[3];
    unsigned char charArray4[4];
    size_t len = encoded.size();
    size_t pos = 0;

    while (len-- && encoded[pos] != '=') {
        char c = encoded[pos++];
        int idx = -1;
        for (int k = 0; k < 64; k++) {
            if (BASE64_CHARS[k] == c) {
                idx = k;
                break;
            }
        }
        if (idx == -1) {
            continue;
        }

        charArray4[i++] = static_cast<unsigned char>(idx);
        if (i == 4) {
            charArray3[0] = (charArray4[0] << 2) + ((charArray4[1] & 0x30) >> 4);
            charArray3[1] = ((charArray4[1] & 0xf) << 4) + ((charArray4[2] & 0x3c) >> 2);
            charArray3[2] = ((charArray4[2] & 0x3) << 6) + charArray4[3];
            for (i = 0; i < 3; i++) {
                result.push_back(charArray3[i]);
            }
            i = 0;
        }
    }

    if (i) {
        for (j = i; j < 4; j++) {
            charArray4[j] = 0;
        }
        charArray3[0] = (charArray4[0] << 2) + ((charArray4[1] & 0x30) >> 4);
        charArray3[1] = ((charArray4[1] & 0xf) << 4) + ((charArray4[2] & 0x3c) >> 2);
        charArray3[2] = ((charArray4[2] & 0x3) << 6) + charArray4[3];
        for (j = 0; j < i - 1; j++) {
            result.push_back(charArray3[j]);
        }
    }

    return result;
}

static std::vector<unsigned char> xorEncrypt(const std::string& plaintext) {
    std::vector<unsigned char> result;
    size_t len = plaintext.size();
    for (size_t i = 0; i < len; i++) {
        result.push_back(static_cast<unsigned char>(plaintext[i]) ^ OBFUSCATION_KEY[i % KEY_LEN]);
    }
    return result;
}

static std::string xorDecrypt(const std::vector<unsigned char>& ciphertext) {
    std::string result;
    size_t len = ciphertext.size();
    for (size_t i = 0; i < len; i++) {
        result += static_cast<char>(ciphertext[i] ^ OBFUSCATION_KEY[i % KEY_LEN]);
    }
    return result;
}

static napi_value EncryptApiKey(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    std::string plainKey;
    if (!ReadUtf8Arg(env, args[0], plainKey)) {
        return CreateStringResult(env, "");
    }

    const std::vector<unsigned char> encrypted = xorEncrypt(plainKey);
    const std::string encoded = base64Encode(encrypted);
    return CreateStringResult(env, encoded);
}

static napi_value DecryptApiKey(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    std::string encodedKey;
    if (!ReadUtf8Arg(env, args[0], encodedKey)) {
        return CreateStringResult(env, "");
    }

    const std::vector<unsigned char> decoded = base64Decode(encodedKey);
    const std::string decrypted = xorDecrypt(decoded);
    return CreateStringResult(env, decrypted);
}

static napi_value ValidateApiKey(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    std::string apiKey;
    if (!ReadUtf8Arg(env, args[0], apiKey)) {
        return CreateBooleanResult(env, false);
    }

    const bool valid = apiKey.length() > 10 && apiKey.substr(0, 3) == "sk-";
    return CreateBooleanResult(env, valid);
}

EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports) {
    napi_property_descriptor desc[] = {
        { "encryptApiKey", nullptr, EncryptApiKey, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "decryptApiKey", nullptr, DecryptApiKey, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "validateApiKey", nullptr, ValidateApiKey, nullptr, nullptr, nullptr, napi_default, nullptr },
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}
EXTERN_C_END

static napi_module secureStoreModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "securestore",
    .nm_priv = ((void *)0),
    .reserved = { 0 },
};

extern "C" __attribute__((constructor)) void RegisterSecureStoreModule(void) {
    napi_module_register(&secureStoreModule);
}
