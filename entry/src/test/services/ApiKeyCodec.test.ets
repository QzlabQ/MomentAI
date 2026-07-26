import { describe, it, expect } from '@ohos/hypium';
import { ApiKeyCodec } from '../../main/ets/services/ApiKeyCodec';

export default function apiKeyCodecTest() {
  describe('ApiKeyCodec', () => {
    it('accepts standard deepseek api key format', 0, () => {
      expect(ApiKeyCodec.validate('sk-ab1aaacbcf444d70bdd6ff38a004aff9')).assertTrue();
      expect(ApiKeyCodec.validate('ab1aaacbcf444d70bdd6ff38a004aff9')).assertFalse();
    });

    it('encrypts compatibly and decrypts back to the original key', 0, () => {
      const apiKey: string = 'sk-ab1aaacbcf444d70bdd6ff38a004aff9';
      const encrypted: string = ApiKeyCodec.encrypt(apiKey);
      const decrypted: string = ApiKeyCodec.decrypt(encrypted);

      expect(encrypted).assertEqual('PgRABAxFPjIEABAGEn9RTTsFAFBRO34HFF5XD0l/Z0ArCVQ=');
      expect(decrypted).assertEqual(apiKey);
    });
  });
}
