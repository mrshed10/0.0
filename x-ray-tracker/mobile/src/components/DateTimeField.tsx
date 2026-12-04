import DateTimePicker, { DateTimePickerAndroid, DateTimePickerEvent } from '@react-native-community/datetimepicker';
import { useState } from 'react';
import { Platform, Pressable, StyleSheet, Text, View } from 'react-native';
import { formatShort } from '../lib/format';
import { colors, radius, space } from '../theme';

/**
 * Date + exact hour picker. Android: native date dialog then time dialog.
 * iOS: inline compact "datetime" picker.
 */
export function DateTimeField({ label, value, onChange }: { label: string; value: Date | null; onChange: (d: Date | null) => void }) {
  const [showIos, setShowIos] = useState(false);

  const open = () => {
    const initial = value ?? new Date();
    if (Platform.OS === 'android') {
      DateTimePickerAndroid.open({
        value: initial,
        mode: 'date',
        maximumDate: new Date(),
        onChange: (e: DateTimePickerEvent, date?: Date) => {
          if (e.type !== 'set' || !date) return;
          DateTimePickerAndroid.open({
            value: date,
            mode: 'time',
            is24Hour: true,
            onChange: (e2: DateTimePickerEvent, time?: Date) => {
              const d = new Date(date);
              if (e2.type === 'set' && time) d.setHours(time.getHours(), time.getMinutes(), 0, 0);
              onChange(d);
            },
          });
        },
      });
    } else {
      if (!value) onChange(initial);
      setShowIos(true);
    }
  };

  return (
    <View style={styles.wrap}>
      <Text style={styles.label}>{label}</Text>
      <View style={styles.row}>
        <Pressable onPress={open} style={styles.box}>
          <Text style={{ color: value ? colors.text : colors.muted, textAlign: 'left' }}>{value ? formatShort(value.toISOString()) : 'اختر التاريخ والساعة'}</Text>
        </Pressable>
        {value ? (
          <Pressable onPress={() => { onChange(null); setShowIos(false); }} hitSlop={10}>
            <Text style={{ color: colors.muted, fontSize: 18 }}>✕</Text>
          </Pressable>
        ) : null}
      </View>
      {Platform.OS === 'ios' && showIos && value ? (
        <DateTimePicker value={value} mode="datetime" display="compact" maximumDate={new Date()} onChange={(_e, d) => d && onChange(d)} />
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { flex: 1, gap: 4 },
  label: { color: colors.muted, fontSize: 12, textAlign: 'left' },
  row: { flexDirection: 'row', alignItems: 'center', gap: space.sm },
  box: { flex: 1, borderWidth: 1, borderColor: colors.border, borderRadius: radius.md, padding: space.md, backgroundColor: colors.card },
});
