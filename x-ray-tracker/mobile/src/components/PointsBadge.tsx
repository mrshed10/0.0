import { useFocusEffect } from 'expo-router';
import { useCallback, useEffect, useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { api, onPointsChange } from '../api/client';
import { colors, radius } from '../theme';

/** Shows today's remaining points; refreshes on focus and after every charged request. */
export function PointsBadge() {
  const [pts, setPts] = useState<{ remaining: number; allowance: number } | null>(null);

  useEffect(() => onPointsChange((remaining, allowance) => setPts({ remaining, allowance })), []);
  useFocusEffect(
    useCallback(() => {
      api.usage().then((u) => setPts({ remaining: u.remaining, allowance: u.allowance })).catch(() => {});
    }, []),
  );

  if (!pts) return null;
  const low = pts.remaining < pts.allowance * 0.2;
  return (
    <View style={[styles.badge, low && { backgroundColor: '#FEF3C7' }]}>
      <Text style={[styles.text, low && { color: colors.warning }]}>⚡ {pts.remaining}/{pts.allowance}</Text>
    </View>
  );
}

const styles = StyleSheet.create({
  badge: { backgroundColor: '#E0F2FE', borderRadius: radius.pill, paddingHorizontal: 10, paddingVertical: 4, marginHorizontal: 12 },
  text: { color: colors.primaryDark, fontWeight: '700', fontSize: 13 },
});
