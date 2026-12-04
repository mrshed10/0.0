import { useEffect, useState } from 'react';
import { ScrollView, Text, View } from 'react-native';
import { checkServer } from '../api/client';
import { Button, Card, ErrorBox, Field, styles } from '../components/ui';
import { DEFAULT_API_URL, getApiUrl, setApiUrl } from '../config';
import { registerDeviceAndPush } from '../lib/push';
import { colors } from '../theme';

export default function SettingsScreen() {
  const [url, setUrl] = useState('');
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<{ ok: boolean; text: string } | null>(null);

  useEffect(() => { getApiUrl().then(setUrl); }, []);

  const save = async () => {
    setBusy(true);
    setStatus(null);
    const saved = await setApiUrl(url);
    setUrl(saved);
    const r = await checkServer(saved);
    if (r.ok) registerDeviceAndPush();
    setStatus(r.ok
      ? { ok: true, text: `✅ تم الاتصال بالخادم (مزود البيانات: ${r.provider === 'mock' ? 'تجريبي' : r.provider})` }
      : { ok: false, text: 'تم الحفظ، لكن تعذّر الوصول للخادم على هذا العنوان.' });
    setBusy(false);
  };

  return (
    <ScrollView contentContainerStyle={styles.screen} keyboardShouldPersistTaps="handled">
      <Card title="عنوان الخادم">
        <Text style={styles.muted}>عنوان خادم X-Ray Tracker (مجلد backend). مثال: https://xray.example.com أو http://192.168.1.20:8080</Text>
        <Field value={url} onChangeText={setUrl} placeholder={DEFAULT_API_URL} keyboardType="url" style={{ textAlign: 'left', writingDirection: 'ltr' }} />
        <Button title="حفظ واختبار الاتصال" onPress={save} loading={busy} />
        {status && status.ok ? <Text style={{ color: colors.success, textAlign: 'left' }}>{status.text}</Text> : null}
        <ErrorBox message={status && !status.ok ? status.text : null} />
      </Card>
      <View style={{ gap: 4 }}>
        <Text style={styles.muted}>إصدار تجريبي مجاني • 100 نقطة يومياً لكل جهاز</Text>
      </View>
    </ScrollView>
  );
}
