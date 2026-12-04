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

export type AppMode = 'server' | 'demo';
const MODE_KEY = 'xray.mode';
let mode: AppMode | null = null;
const modeListeners = new Set<(m: AppMode) => void>();

/**
 * 'demo' runs entirely on the phone with fake data (no server needed).
 * Default: demo when the build has no real server address baked in.
 */
export async function getMode(): Promise<AppMode> {
  if (!mode) {
    const saved = (await AsyncStorage.getItem(MODE_KEY)) as AppMode | null;
    const savedUrl = await AsyncStorage.getItem(KEY);
    const noServer = !savedUrl && /localhost|127\.0\.0\.1/.test(DEFAULT_API_URL);
    mode = saved ?? (noServer ? 'demo' : 'server');
  }
  return mode;
}

export async function setMode(m: AppMode) {
  mode = m;
  await AsyncStorage.setItem(MODE_KEY, m);
  modeListeners.forEach((l) => l(m));
}

export function onModeChange(l: (m: AppMode) => void) {
  modeListeners.add(l);
  return () => void modeListeners.delete(l);
}

export const EAS_PROJECT_ID: string | undefined =
  (Constants.expoConfig?.extra?.eas?.projectId as string | undefined) || undefined;
