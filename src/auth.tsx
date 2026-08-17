import { createContext, createElement, useContext, useEffect, useMemo, useState, type ReactNode } from 'react';
import { api, clearTokens, getAccessToken, setTokens } from './api';

export type HeroMe = {
  hero: { id: number; phone: string; name: string | null; status: string };
  accessLevel: 'ONBOARDING' | 'PENDING' | 'VERIFIED' | string;
  isVerified: boolean;
  requiresOnboarding: boolean;
  applicationStatus: string;
};

type Ctx = {
  ready: boolean;
  me: HeroMe | null;
  sendOtp: (phone: string) => Promise<void>;
  login: (phone: string, otp: string) => Promise<void>;
  logout: () => Promise<void>;
  refreshMe: () => Promise<void>;
};

const AuthContext = createContext<Ctx | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [ready, setReady] = useState(false);
  const [me, setMe] = useState<HeroMe | null>(null);

  async function refreshMe() {
    setMe(await api<HeroMe>('/auth/hero/me'));
  }

  useEffect(() => {
    void (async () => {
      if (await getAccessToken()) {
        try {
          await refreshMe();
        } catch {
          await clearTokens();
        }
      }
      setReady(true);
    })();
  }, []);

  const value = useMemo<Ctx>(
    () => ({
      ready,
      me,
      refreshMe,
      sendOtp: async (phone) => {
        await api('/auth/hero/send-otp', { method: 'POST', body: JSON.stringify({ phone }) }, false);
      },
      login: async (phone, otp) => {
        const data = await api<HeroMe & { accessToken: string; refreshToken: string }>(
          '/auth/hero/verify-otp',
          { method: 'POST', body: JSON.stringify({ phone, otp }) },
          false,
        );
        await setTokens(data.accessToken, data.refreshToken);
        setMe(data);
      },
      logout: async () => {
        await clearTokens();
        setMe(null);
      },
    }),
    [ready, me],
  );

  return createElement(AuthContext.Provider, { value }, children);
}

export function useAuth() {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error('AuthProvider required');
  return ctx;
}
