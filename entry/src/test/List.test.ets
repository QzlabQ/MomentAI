import localUnitTest from './LocalUnit.test';
import deepSeekStreamParserTest from './llm/DeepSeekStreamParser.test';
import deepSeekLLMClientTest from './llm/DeepSeekLLMClient.test';
import aiServiceTest from './services/AIService.test';

export default function testsuite() {
  localUnitTest();
  deepSeekStreamParserTest();
  deepSeekLLMClientTest();
  aiServiceTest();
}
