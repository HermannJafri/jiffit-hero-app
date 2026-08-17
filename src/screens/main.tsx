import { useEffect, useState } from 'react';
import { ActivityIndicator, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { api } from '../api';
import { useAuth } from '../auth';
import { colors } from '../theme';

const DEV_JPEG =
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wAAAAgICAgICAgKCgoKCgsMDAwMDAwNDQ0NDQ0REREREREYGBgYGBgYICAgICAgJCQkJCQkMDAwMDAwNDQ0NDQ0NP/AABEIAAEAAQMBIgACEQEDEQH/xAAfAAABBQEBAQEBAQAAAAAAAAAAAQIDBAUGBwgJCgv/2gAIAQEAAT8Af//Z';

export function Splash({ onReady }: { onReady: (authed: boolean) => void }) {
  const { ready, me } = useAuth();
  useEffect(() => {
    if (ready) onReady(Boolean(me));
  }, [ready, me, onReady]);
  return (
    <View style={styles.splash}>
      <Text style={styles.brand}>JIFFIT HERO</Text>
      <ActivityIndicator color="#fff" />
    </View>
  );
}

export function Phone({ onSent }: { onSent: (phone: string) => void }) {
  const { sendOtp } = useAuth();
  const [phone, setPhone] = useState('');
  const [error, setError] = useState<string | null>(null);
  return (
    <View style={styles.page}>
      <Text style={styles.title}>Hero login</Text>
      <TextInput value={phone} onChangeText={setPhone} keyboardType="phone-pad" placeholder="Mobile number" style={styles.input} />
      {error ? <Text style={styles.error}>{error}</Text> : null}
      <Pressable
        style={styles.button}
        onPress={async () => {
          try {
            await sendOtp(phone);
            onSent(phone);
          } catch (err) {
            setError(err instanceof Error ? err.message : 'OTP failed');
          }
        }}
      >
        <Text style={styles.buttonText}>Send OTP</Text>
      </Pressable>
    </View>
  );
}

export function Otp({ phone, onDone }: { phone: string; onDone: () => void }) {
  const { login } = useAuth();
  const [otp, setOtp] = useState('');
  const [error, setError] = useState<string | null>(null);
  return (
    <View style={styles.page}>
      <Text style={styles.title}>Enter OTP</Text>
      <TextInput value={otp} onChangeText={setOtp} keyboardType="number-pad" maxLength={6} style={styles.input} />
      {error ? <Text style={styles.error}>{error}</Text> : null}
      <Pressable
        style={styles.button}
        onPress={async () => {
          try {
            await login(phone, otp);
            onDone();
          } catch (err) {
            setError(err instanceof Error ? err.message : 'Invalid OTP');
          }
        }}
      >
        <Text style={styles.buttonText}>Verify</Text>
      </Pressable>
    </View>
  );
}

export function Pending() {
  const { me, logout } = useAuth();
  return (
    <View style={styles.page}>
      <Text style={styles.title}>Verification pending</Text>
      <Text style={styles.muted}>Status: {me?.applicationStatus}. Operations must verify your profile before jobs appear.</Text>
      <Pressable style={styles.button} onPress={() => void logout()}>
        <Text style={styles.buttonText}>Sign out</Text>
      </Pressable>
    </View>
  );
}

type Hub = { id: number; name: string };
type Offer = { id: number; bookingId: number; booking: { bookingNo: string; customerName: string; serviceAddress: string; scheduledFromTime: string | null } };
type Job = { id: number; bookingNo: string; status: string; serviceAddress: string; customerName: string; startOtp?: string | null };

export function Home({ onJob }: { onJob: (id: number) => void }) {
  const [hubs, setHubs] = useState<Hub[]>([]);
  const [hubId, setHubId] = useState<number | null>(null);
  const [offers, setOffers] = useState<Offer[]>([]);
  const [jobs, setJobs] = useState<Job[]>([]);
  const [lat, setLat] = useState('25.5941');
  const [lng, setLng] = useState('85.1376');
  const [error, setError] = useState<string | null>(null);

  async function load() {
    const [hubRows, offerRows, jobRows] = await Promise.all([
      api<Hub[]>('/public/hubs', {}, false),
      api<Offer[]>('/hero/me/offers'),
      api<Job[]>('/hero/me/jobs?filter=active'),
    ]);
    setHubs(hubRows);
    setOffers(offerRows);
    setJobs(jobRows);
    if (!hubId && hubRows[0]) setHubId(hubRows[0].id);
  }
  useEffect(() => {
    void load().catch((err: Error) => setError(err.message));
  }, []);

  return (
    <ScrollView contentContainerStyle={{ padding: 16 }}>
      <Text style={styles.title}>Duty</Text>
      {hubs.map((hub) => (
        <Pressable key={hub.id} style={[styles.chip, hubId === hub.id && styles.chipOn]} onPress={() => setHubId(hub.id)}>
          <Text>{hub.name}</Text>
        </Pressable>
      ))}
      <TextInput value={lat} onChangeText={setLat} style={styles.input} placeholder="Latitude" />
      <TextInput value={lng} onChangeText={setLng} style={styles.input} placeholder="Longitude" />
      <Pressable
        style={styles.button}
        onPress={async () => {
          if (!hubId) return;
          try {
            await api('/hero/me/attendance/check-in', {
              method: 'POST',
              body: JSON.stringify({ hubId, latitude: Number(lat), longitude: Number(lng) }),
            });
            await load();
          } catch (err) {
            setError(err instanceof Error ? err.message : 'Check-in failed');
          }
        }}
      >
        <Text style={styles.buttonText}>Check in</Text>
      </Pressable>
      <Pressable
        style={[styles.button, { backgroundColor: colors.dark }]}
        onPress={async () => {
          try {
            await api('/hero/me/attendance/check-out', { method: 'POST', body: JSON.stringify({}) });
            await load();
          } catch (err) {
            setError(err instanceof Error ? err.message : 'Check-out failed');
          }
        }}
      >
        <Text style={styles.buttonText}>Check out</Text>
      </Pressable>
      <Text style={styles.section}>Offers</Text>
      {offers.length === 0 ? <Text style={styles.muted}>No live offers.</Text> : null}
      {offers.map((offer) => (
        <View key={offer.id} style={styles.card}>
          <Text style={styles.name}>{offer.booking.bookingNo}</Text>
          <Text style={styles.muted}>{offer.booking.customerName} · {offer.booking.serviceAddress}</Text>
          <View style={{ flexDirection: 'row', gap: 8, marginTop: 8 }}>
            <Pressable style={styles.small} onPress={async () => { await api(`/hero/me/jobs/${offer.bookingId}/accept`, { method: 'POST' }); await load(); }}>
              <Text style={styles.buttonText}>Accept</Text>
            </Pressable>
            <Pressable style={[styles.small, { backgroundColor: colors.danger }]} onPress={async () => { await api(`/hero/me/jobs/${offer.bookingId}/decline`, { method: 'POST', body: JSON.stringify({ reason: 'Not available' }) }); await load(); }}>
              <Text style={styles.buttonText}>Decline</Text>
            </Pressable>
          </View>
        </View>
      ))}
      <Text style={styles.section}>Active jobs</Text>
      {jobs.map((job) => (
        <Pressable key={job.id} style={styles.card} onPress={() => onJob(job.id)}>
          <Text style={styles.name}>{job.bookingNo}</Text>
          <Text style={styles.muted}>{job.status} · {job.customerName}</Text>
        </Pressable>
      ))}
      {error ? <Text style={styles.error}>{error}</Text> : null}
    </ScrollView>
  );
}

export function Job({ id }: { id: number }) {
  const [job, setJob] = useState<Job | null>(null);
  const [otp, setOtp] = useState('');
  const [error, setError] = useState<string | null>(null);
  async function load() {
    setJob(await api<Job>(`/hero/me/jobs/${id}`));
  }
  useEffect(() => {
    void load().catch((err: Error) => setError(err.message));
  }, [id]);

  async function advance(to: 'ON_THE_WAY' | 'ARRIVED' | 'IN_PROGRESS' | 'COMPLETED') {
    try {
      if (to === 'IN_PROGRESS' || to === 'COMPLETED') {
        await api(`/hero/me/jobs/${id}/photos`, {
          method: 'POST',
          body: JSON.stringify({
            kind: to === 'IN_PROGRESS' ? 'before' : 'after',
            dataBase64: DEV_JPEG,
            filename: `${to}.jpg`,
            contentType: 'image/jpeg',
          }),
        });
      }
      await api(`/hero/me/jobs/${id}/advance`, {
        method: 'POST',
        body: JSON.stringify({ to, startOtp: to === 'IN_PROGRESS' ? otp : undefined }),
      });
      await load();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Advance failed');
    }
  }

  if (!job) return <View style={styles.page}><ActivityIndicator color={colors.primary} /></View>;
  return (
    <ScrollView contentContainerStyle={{ padding: 16 }}>
      <Text style={styles.title}>{job.bookingNo}</Text>
      <Text style={styles.muted}>{job.status}</Text>
      <Text style={styles.muted}>{job.serviceAddress}</Text>
      <TextInput placeholder="Start OTP from customer" value={otp} onChangeText={setOtp} style={styles.input} keyboardType="number-pad" />
      <Pressable style={styles.button} onPress={() => void advance('ON_THE_WAY')}><Text style={styles.buttonText}>On the way</Text></Pressable>
      <Pressable style={styles.button} onPress={() => void advance('ARRIVED')}><Text style={styles.buttonText}>Arrived</Text></Pressable>
      <Pressable style={styles.button} onPress={() => void advance('IN_PROGRESS')}><Text style={styles.buttonText}>Start job</Text></Pressable>
      <Pressable style={styles.button} onPress={() => void advance('COMPLETED')}><Text style={styles.buttonText}>Complete</Text></Pressable>
      {error ? <Text style={styles.error}>{error}</Text> : null}
    </ScrollView>
  );
}

export function Leaves() {
  const [reason, setReason] = useState('');
  const [rows, setRows] = useState<Array<{ id: number; type: string; status: string; fromDate: string; toDate: string }>>([]);
  useEffect(() => {
    void api<typeof rows>('/hero/me/leaves').then(setRows);
  }, []);
  return (
    <ScrollView contentContainerStyle={{ padding: 16 }}>
      <Text style={styles.title}>Leave</Text>
      {rows.map((row) => (
        <View key={row.id} style={styles.card}>
          <Text>{row.type} · {row.status}</Text>
          <Text style={styles.muted}>{row.fromDate.slice(0, 10)} → {row.toDate.slice(0, 10)}</Text>
        </View>
      ))}
      <TextInput value={reason} onChangeText={setReason} placeholder="Reason" style={styles.input} />
      <Pressable
        style={styles.button}
        onPress={async () => {
          const today = new Date().toISOString().slice(0, 10);
          await api('/hero/me/leaves', {
            method: 'POST',
            body: JSON.stringify({ type: 'CASUAL', fromDate: today, toDate: today, reason }),
          });
          setRows(await api('/hero/me/leaves'));
        }}
      >
        <Text style={styles.buttonText}>Request today off</Text>
      </Pressable>
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  splash: { flex: 1, backgroundColor: colors.primary, alignItems: 'center', justifyContent: 'center' },
  brand: { color: '#fff', letterSpacing: 3, fontWeight: '800', fontSize: 24, marginBottom: 20 },
  page: { flex: 1, padding: 24, justifyContent: 'center', backgroundColor: colors.background },
  title: { fontSize: 26, fontWeight: '800', color: colors.text, marginBottom: 8 },
  section: { fontWeight: '800', marginTop: 20, marginBottom: 8, color: colors.text },
  muted: { color: colors.muted, marginTop: 6 },
  input: { backgroundColor: colors.surface, borderRadius: 12, padding: 12, marginTop: 8, borderWidth: 1, borderColor: '#E9D5FF' },
  button: { backgroundColor: colors.primary, borderRadius: 12, padding: 14, alignItems: 'center', marginTop: 12 },
  small: { backgroundColor: colors.primary, borderRadius: 10, paddingVertical: 8, paddingHorizontal: 12 },
  buttonText: { color: '#fff', fontWeight: '700' },
  error: { color: colors.danger, marginTop: 8 },
  card: { backgroundColor: colors.surface, borderRadius: 14, padding: 14, marginBottom: 10 },
  name: { fontWeight: '700', color: colors.text },
  chip: { backgroundColor: colors.surface, padding: 10, borderRadius: 10, marginBottom: 8, borderWidth: 1, borderColor: '#E9D5FF' },
  chipOn: { borderColor: colors.primary, backgroundColor: '#F3E8FF' },
});
