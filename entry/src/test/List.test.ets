import localUnitTest from './LocalUnit.test';
import deepSeekStreamParserTest from './llm/DeepSeekStreamParser.test';
import deepSeekLLMClientTest from './llm/DeepSeekLLMClient.test';

export default function testsuite() {
  localUnitTest();
  deepSeekStreamParserTest();
  deepSeekLLMClientTest();
}
