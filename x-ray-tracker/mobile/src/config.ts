import AsyncStorage from '@react-native-async-storage/async-storage';
import Constants from 'expo-constants';

const KEY = 'xray.apiUrl';

/** Build-time default: EXPO_PUBLIC_API_URL (.env) wins over app.json → extra.apiUrl. */
export const DEFAULT_API_URL: string = clean(
  process.env.EXPO_PUBLIC_API_URL || (Constants.expoConfig?.extra?.apiUrl as string | undefined) || 'http://localhost:8080',
);

let current = DEFAULT_API_URL;
let loaded = false;

function clean(url: string) {
  let u = url.trim().replace(/\/+$/, '');
  if (u && !/^https?:\/\//i.test(u)) u = `http://${u}`;
  return u;
}

/** Server address; the user can change it in the settings screen without rebuilding the APK. */
export async function getApiUrl(): Promise<string> {
  if (!loaded) {
    current = clean((await AsyncStorage.getItem(KEY)) || DEFAULT_API_URL);
    loaded = true;
  }
  return current;
}

export async function setApiUrl(url: string): Promise<string> {
  const u = clean(url) || DEFAULT_API_URL;
  current = u;
  loaded = true;
  if (u === DEFAULT_API_URL) await AsyncStorage.removeItem(KEY);
  else await AsyncStorage.setItem(KEY, u);
  return u;
}

export const EAS_PROJECT_ID: string | undefined =
  (Constants.expoConfig?.extra?.eas?.projectId as string | undefined) || undefined;
