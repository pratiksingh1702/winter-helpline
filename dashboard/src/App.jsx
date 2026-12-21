import React, { useState } from 'react';
import { BrowserRouter, Link, Navigate, Route, Routes } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { AuthProvider, useAuth } from './auth/AuthContext';
import { ENV } from './config/env';
import LandingPage from './pages/LandingPage';
import NeedHelpPage from './pages/NeedHelpPage';
import NgoDashboard from './pages/NgoDashboard';
import OperatorConsole from './pages/OperatorConsole';

const queryClient = new QueryClient({
  defaultOptions: {
    queries: {
      retry: false,
      refetchOnWindowFocus: false,
    },
  },
});

function LoginPage() {
  const { signIn, isAuthenticated, isOperator, isNgo } = useAuth();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState(null);
  const [submitting, setSubmitting] = useState(false);

  if (isAuthenticated) {
    if (isOperator) return <Navigate to="/operator" replace />;
    if (isNgo) return <Navigate to="/ngo" replace />;
  }

  async function onSubmit(e) {
    e.preventDefault();
    setError(null);
    setSubmitting(true);
    try {
      await signIn(email, password);
    } catch (err) {
      setError(err?.message || 'Sign-in failed');
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <div className="login-wrap">
      <form className="card login-card" onSubmit={onSubmit}>
        <h2 style={{ marginTop: 0, marginBottom: 4 }}>Winter Helpline Portal</h2>
        <p className="muted" style={{ marginTop: 0, marginBottom: 18 }}>
          Sign in with your verified NGO or Operator account.
        </p>
        {error && <div className="alert alert-error">{error}</div>}
        <div className="field">
          <label htmlFor="email">Email</label>
          <input
            id="email"
            type="email"
            required
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            placeholder="ngo@organization.example"
          />
        </div>
        <div className="field">
          <label htmlFor="password">Password</label>
          <input
            id="password"
            type="password"
            required
            value={password}
            onChange={(e) => setPassword(e.target.value)}
          />
        </div>
        <button className="btn btn-primary" style={{ width: '100%' }} disabled={submitting}>
          {submitting ? 'Signing in...' : 'Sign In'}
        </button>
        <div style={{ marginTop: 14, textAlign: 'center' }}>
          <Link className="nav-link" to="/">
            ← Back to Winter Helpline Home
          </Link>
        </div>
        <p className="muted" style={{ marginTop: 14, marginBottom: 0, textAlign: 'center', fontSize: 12 }}>
          No smartphone? Call <a href={`tel:${ENV.demoLineDial}`}>{ENV.demoLineDisplay}</a> • In an emergency, call 112
        </p>
      </form>
    </div>
  );
}

function TopBar({ title }) {
  const { email, groups, signOut } = useAuth();
  return (
    <>
      <div
        style={{
          background: '#0f172a',
          color: '#e2e8f0',
          fontSize: 12,
          textAlign: 'center',
          padding: '6px 12px',
        }}
      >
        No smartphone? Call{' '}
        <a href={`tel:${ENV.demoLineDial}`} style={{ color: '#fde68a', fontWeight: 700 }}>
          {ENV.demoLineDisplay}
        </a>{' '}
        • In an emergency, call 112
      </div>
      <header className="topbar">
      <div className="brand">
        <span>Winter Helpline</span>
        <span className="badge">{title}</span>
      </div>
      <div className="nav-actions">
        <span className="muted">
          {email} ({groups.join(', ')})
        </span>
        <button className="btn btn-secondary" onClick={signOut}>
          Sign out
        </button>
      </div>
    </header>
    </>
  );
}

function RequireRole({ role, children }) {
  const { isAuthenticated, isNgo, isOperator, loadingMe } = useAuth();
  if (!isAuthenticated) return <Navigate to="/login" replace />;
  if (loadingMe) return <div className="container">Loading profile...</div>;
  if (role === 'ngo' && !isNgo) return <Navigate to="/operator" replace />;
  if (role === 'operator' && !isOperator) return <Navigate to="/ngo" replace />;
  return children;
}

function HomeRedirect() {
  const { isAuthenticated, isOperator, isNgo } = useAuth();
  if (!isAuthenticated) return <Navigate to="/login" replace />;
  if (isOperator) return <Navigate to="/operator" replace />;
  if (isNgo) return <Navigate to="/ngo" replace />;
  return <Navigate to="/login" replace />;
}

export default function App() {
  return (
    <QueryClientProvider client={queryClient}>
      <AuthProvider>
        <BrowserRouter>
          <Routes>
            <Route path="/" element={<LandingPage />} />
            <Route path="/request" element={<NeedHelpPage />} />
            <Route path="/login" element={<LoginPage />} />
            <Route
              path="/ngo"
              element={
                <RequireRole role="ngo">
                  <NgoDashboard TopBar={TopBar} />
                </RequireRole>
              }
            />
            <Route
              path="/operator"
              element={
                <RequireRole role="operator">
                  <OperatorConsole TopBar={TopBar} />
                </RequireRole>
              }
            />
            <Route path="*" element={<HomeRedirect />} />
          </Routes>
        </BrowserRouter>
      </AuthProvider>
    </QueryClientProvider>
  );
}
