import localUnitTest from './LocalUnit.test';
import deepSeekStreamParserTest from './llm/DeepSeekStreamParser.test';
import deepSeekLLMClientTest from './llm/DeepSeekLLMClient.test';
import deepSeekChatFlowTest from './pages/DeepSeekChatFlow.test';
import apiKeyCodecTest from './services/ApiKeyCodec.test';
import aiServiceTest from './services/AIService.test';

export default function testsuite() {
  localUnitTest();
  deepSeekStreamParserTest();
  deepSeekLLMClientTest();
  deepSeekChatFlowTest();
  apiKeyCodecTest();
  aiServiceTest();
}
