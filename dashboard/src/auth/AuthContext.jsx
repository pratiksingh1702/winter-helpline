import React, { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react';
import { ENV } from '../config/env';
import { apiRequest, ApiError, configureApiAuth } from '../api/client';

const STORAGE_KEY = 'wh_dashboard_session';
const AuthContext = createContext(null);

function decodeJwtClaims(token) {
  try {
    const part = token.split('.')[1];
    const base64 = part.replace(/-/g, '+').replace(/_/g, '/');
    const json = decodeURIComponent(
      atob(base64)
        .split('')
        .map((c) => '%' + ('00' + c.charCodeAt(0).toString(16)).slice(-2))
        .join('')
    );
    return JSON.parse(json);
  } catch {
    return {};
  }
}

export function AuthProvider({ children }) {
  const [session, setSession] = useState(() => {
    try {
      const raw = sessionStorage.getItem(STORAGE_KEY);
      return raw ? JSON.parse(raw) : null;
    } catch {
      return null;
    }
  });
  const [me, setMe] = useState(null);
  const [loadingMe, setLoadingMe] = useState(false);

  const signOut = useCallback(() => {
    sessionStorage.removeItem(STORAGE_KEY);
    setSession(null);
    setMe(null);
  }, []);

  useEffect(() => {
    configureApiAuth({
      getToken: () => session?.idToken || null,
      onUnauthorized: signOut,
    });
  }, [session, signOut]);

  const fetchMe = useCallback(
    async (token) => {
      setLoadingMe(true);
      try {
        const data = await apiRequest('/v1/me', { tokenOverride: token });
        setMe(data);
        return data;
      } catch (err) {
        if (err instanceof ApiError && err.status === 401) {
          signOut();
        }
        throw err;
      } finally {
        setLoadingMe(false);
      }
    },
    [signOut]
  );

  useEffect(() => {
    if (session?.idToken && !me) {
      fetchMe(session.idToken).catch(() => {});
    }
  }, [session, me, fetchMe]);

  const signIn = useCallback(
    async (email, password) => {
      const endpoint = `https://cognito-idp.${ENV.awsRegion}.amazonaws.com/`;
      const res = await fetch(endpoint, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/x-amz-json-1.1',
          'X-Amz-Target': 'AWSCognitoIdentityProviderService.InitiateAuth',
        },
        body: JSON.stringify({
          AuthFlow: 'USER_PASSWORD_AUTH',
          ClientId: ENV.cognitoClientId,
          AuthParameters: {
            USERNAME: email.trim(),
            PASSWORD: password,
          },
        }),
      });

      const payload = await res.json();
      if (!res.ok) {
        throw new Error(payload?.message || 'Cognito sign-in failed');
      }

      const idToken = payload?.AuthenticationResult?.IdToken;
      if (!idToken) {
        throw new Error('Authentication did not return an ID token');
      }

      const claims = decodeJwtClaims(idToken);
      const nextSession = {
        idToken,
        email: claims.email || email.trim(),
        groups: Array.isArray(claims['cognito:groups']) ? claims['cognito:groups'] : [],
      };
      sessionStorage.setItem(STORAGE_KEY, JSON.stringify(nextSession));
      setSession(nextSession);

      const profile = await fetchMe(idToken);
      return { session: nextSession, profile };
    },
    [fetchMe]
  );

  const value = useMemo(() => {
    const groups = me?.groups || session?.groups || [];
    const isOperator = groups.includes('operator') || groups.includes('admin');
    const isNgo = groups.includes('ngo');
    return {
      isAuthenticated: Boolean(session?.idToken),
      idToken: session?.idToken || null,
      email: me?.email || session?.email || null,
      groups,
      party: me?.party || null,
      isOperator,
      isNgo,
      loadingMe,
      signIn,
      signOut,
      refreshMe: () => (session?.idToken ? fetchMe(session.idToken) : Promise.resolve(null)),
    };
  }, [session, me, loadingMe, signIn, signOut, fetchMe]);

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth() {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error('useAuth must be used inside AuthProvider');
  return ctx;
}
