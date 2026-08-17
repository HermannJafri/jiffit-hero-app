import { StatusBar } from 'expo-status-bar';
import { useMemo, useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context';
import { AuthProvider, useAuth } from './src/auth';
import { colors } from './src/theme';
import { Home, Job, Leaves, Otp, Pending, Phone, Splash } from './src/screens/main';

type Route =
  | { name: 'splash' }
  | { name: 'phone' }
  | { name: 'otp'; phone: string }
  | { name: 'home' }
  | { name: 'job'; id: number }
  | { name: 'leaves' };

function Shell() {
  const { ready, me, logout } = useAuth();
  const [route, setRoute] = useState<Route>({ name: 'splash' });
  const verified = Boolean(me?.isVerified);

  const screen = useMemo(() => {
    if (!ready || route.name === 'splash') return <Splash onReady={(authed) => setRoute(authed ? { name: 'home' } : { name: 'phone' })} />;
    if (!me) {
      if (route.name === 'otp') return <Otp phone={route.phone} onDone={() => setRoute({ name: 'home' })} />;
      return <Phone onSent={(phone) => setRoute({ name: 'otp', phone })} />;
    }
    if (!verified) return <Pending />;
    if (route.name === 'job') return <Job id={route.id} />;
    if (route.name === 'leaves') return <Leaves />;
    return <Home onJob={(id) => setRoute({ name: 'job', id })} />;
  }, [ready, me, route, verified]);

  return (
    <SafeAreaView style={styles.safe} edges={['top', 'bottom']}>
      <StatusBar style={route.name === 'splash' ? 'light' : 'dark'} />
      {me && verified && route.name !== 'home' ? (
        <Pressable onPress={() => setRoute({ name: 'home' })} style={styles.back}><Text style={styles.backText}>Back</Text></Pressable>
      ) : null}
      <View style={{ flex: 1 }}>{screen}</View>
      {me && verified ? (
        <View style={styles.tabs}>
          <Pressable style={styles.tab} onPress={() => setRoute({ name: 'home' })}><Text style={styles.tabText}>Jobs</Text></Pressable>
          <Pressable style={styles.tab} onPress={() => setRoute({ name: 'leaves' })}><Text style={styles.tabText}>Leave</Text></Pressable>
          <Pressable style={styles.tab} onPress={async () => { await logout(); setRoute({ name: 'phone' }); }}><Text style={styles.tabText}>Sign out</Text></Pressable>
        </View>
      ) : null}
    </SafeAreaView>
  );
}

export default function App() {
  return (
    <SafeAreaProvider>
      <AuthProvider>
        <Shell />
      </AuthProvider>
    </SafeAreaProvider>
  );
}

const styles = StyleSheet.create({
  safe: { flex: 1, backgroundColor: colors.background },
  tabs: { flexDirection: 'row', borderTopWidth: 1, borderColor: '#E9D5FF', backgroundColor: colors.surface },
  tab: { flex: 1, paddingVertical: 12, alignItems: 'center' },
  tabText: { color: colors.primary, fontWeight: '700' },
  back: { padding: 12 },
  backText: { color: colors.primary, fontWeight: '700' },
});
