import { useFocusEffect } from 'expo-router';
import { useCallback, useEffect, useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { api, onPointsChange } from '../api/client';
import { AppMode, getMode, onModeChange } from '../config';
import { colors, radius } from '../theme';

/** Today's remaining points (+ a "demo" tag in demo mode). Refreshes on focus, mode change and every charged request. */
export function PointsBadge() {
  const [pts, setPts] = useState<{ remaining: number; allowance: number } | null>(null);
  const [mode, setMode] = useState<AppMode | null>(null);

  const refresh = useCallback(() => {
    getMode().then(setMode);
    api.usage().then((u) => setPts({ remaining: u.remaining, allowance: u.allowance })).catch(() => setPts(null));
  }, []);

  useEffect(() => onPointsChange((remaining, allowance) => setPts({ remaining, allowance })), []);
  useEffect(() => onModeChange(() => refresh()), [refresh]);
  useFocusEffect(refresh);

  const low = pts ? pts.remaining < pts.allowance * 0.2 : false;
  return (
    <View style={styles.row}>
      {mode === 'demo' ? (
        <View style={[styles.badge, styles.demo]}>
          <Text style={[styles.text, { color: '#7C3AED' }]}>تجريبي</Text>
        </View>
      ) : null}
      {pts ? (
        <View style={[styles.badge, low && { backgroundColor: '#FEF3C7' }]}>
          <Text style={[styles.text, low && { color: colors.warning }]}>⚡ {pts.remaining}/{pts.allowance}</Text>
        </View>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  row: { flexDirection: 'row', alignItems: 'center', gap: 6, marginHorizontal: 12 },
  badge: { backgroundColor: '#E0F2FE', borderRadius: radius.pill, paddingHorizontal: 10, paddingVertical: 4 },
  demo: { backgroundColor: '#EDE9FE' },
  text: { color: colors.primaryDark, fontWeight: '700', fontSize: 13 },
});
