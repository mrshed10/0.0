import Constants from 'expo-constants';

/** Backend base URL: EXPO_PUBLIC_API_URL (.env) wins over app.json → extra.apiUrl. */
export const API_URL: string = (
  process.env.EXPO_PUBLIC_API_URL ||
  (Constants.expoConfig?.extra?.apiUrl as string | undefined) ||
  'http://localhost:8080'
).replace(/\/$/, '');

export const EAS_PROJECT_ID: string | undefined =
  (Constants.expoConfig?.extra?.eas?.projectId as string | undefined) || undefined;
