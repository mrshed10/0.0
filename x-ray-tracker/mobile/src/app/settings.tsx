import { useEffect, useState } from 'react';
import { ScrollView, Text } from 'react-native';
import { checkServer } from '../api/client';
import { Button, Card, ErrorBox, Field, Segmented, styles } from '../components/ui';
import { AppMode, DEFAULT_API_URL, getApiUrl, getMode, setApiUrl, setMode } from '../config';
import { registerDeviceAndPush } from '../lib/push';
import { colors } from '../theme';

export default function SettingsScreen() {
  const [mode, setModeState] = useState<AppMode>('demo');
  const [url, setUrl] = useState('');
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<{ ok: boolean; text: string } | null>(null);

  useEffect(() => {
    getApiUrl().then(setUrl);
    getMode().then(setModeState);
  }, []);

  const changeMode = async (m: AppMode) => {
    setModeState(m);
    setStatus(null);
    await setMode(m);
  };

  const save = async () => {
    setBusy(true);
    setStatus(null);
    const saved = await setApiUrl(url);
    setUrl(saved);
    const r = await checkServer(saved);
    if (r.ok) {
      await setMode('server');
      setModeState('server');
      registerDeviceAndPush();
    }
    setStatus(
      r.ok
        ? { ok: true, text: `✅ تم الاتصال بالخادم (مزود البيانات: ${r.provider === 'mock' ? 'بيانات تجريبية من الخادم' : r.provider})` }
        : { ok: false, text: 'تم حفظ العنوان، لكن تعذّر الوصول للخادم عليه. تأكد من العنوان وأن الخادم يعمل.' },
    );
    setBusy(false);
  };

  return (
    <ScrollView contentContainerStyle={styles.screen} keyboardShouldPersistTaps="handled">
      <Card title="مصدر البيانات">
        <Segmented<AppMode>
          value={mode}
          onChange={changeMode}
          options={[
            { value: 'demo', label: '🧪 عرض تجريبي' },
            { value: 'server', label: '🌐 خادم حقيقي' },
          ]}
        />
        <Text style={styles.muted}>
          {mode === 'demo'
            ? 'الوضع التجريبي يعمل بدون إنترنت أو خادم، وكل النتائج فيه بيانات وهمية لتجربة الواجهة فقط.'
            : 'البيانات الحقيقية تأتي من خادم X-Ray Tracker على العنوان أدناه.'}
        </Text>
      </Card>

      {mode === 'server' ? (
        <Card title="عنوان الخادم">
          <Text style={styles.muted}>مثال: https://xray-tracker.onrender.com أو http://192.168.1.20:8080</Text>
          <Field value={url} onChangeText={setUrl} placeholder={DEFAULT_API_URL} keyboardType="url" style={{ textAlign: 'left', writingDirection: 'ltr' }} />
          <Button title="حفظ واختبار الاتصال" onPress={save} loading={busy} />
          {status?.ok ? <Text style={{ color: colors.success, textAlign: 'left' }}>{status.text}</Text> : null}
          <ErrorBox message={status && !status.ok ? status.text : null} />
        </Card>
      ) : null}

      <Text style={styles.muted}>إصدار تجريبي مجاني • 100 نقطة يومياً</Text>
    </ScrollView>
  );
}
