import { env } from '../config.ts';
import { MockProvider } from './mock.ts';
import { TwitterApiIoProvider } from './twitterApiIo.ts';
import type { DataProvider } from './types.ts';

/** Single switch point for the data vendor. Add new vendors here. */
export function createProvider(): DataProvider {
  switch (env.dataProvider) {
    case 'twitterapi_io':
      return new TwitterApiIoProvider();
    case 'mock':
      return new MockProvider();
    default:
      throw new Error(`Unknown DATA_PROVIDER "${env.dataProvider}"`);
  }
}

export * from './types.ts';
