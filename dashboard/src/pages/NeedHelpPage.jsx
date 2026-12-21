import React, { useState } from 'react';
import { Link, useSearchParams } from 'react-router-dom';
import { useMutation, useQuery } from '@tanstack/react-query';
import { apiRequest } from '../api/client';
import { ENV } from '../config/env';

const NEED_CHIPS = ['BLANKET', 'FOOD', 'SHELTER', 'MEDICAL', 'CLOTHING', 'HEATING_FUEL'];

const STAGE_STEPS = [
  { key: 'SUBMITTED', label: 'Submitted' },
  { key: 'MATCHING', label: 'Matching NGOs' },
  { key: 'CLAIMED', label: 'NGO Claimed' },
  { key: 'RESOLVED', label: 'Help Delivered' },
];

function stageIndex(status) {
  if (!status || status === 'EXTRACTING' || status === 'NEEDS_DETAILS' || status === 'UNCLEAR') return 0;
  if (status === 'TRIAGED' || status === 'MATCHING' || status === 'NOTIFIED' || status === 'ESCALATED') return 1;
  if (status === 'CLAIMED' || status === 'ARRANGED') return 2;
  if (status === 'RESOLVED') return 3;
  return 0;
}

export default function NeedHelpPage() {
  const [searchParams, setSearchParams] = useSearchParams();
  const initialId = searchParams.get('id') || '';
  const initialToken = searchParams.get('token') || '';

  const [tracking, setTracking] = useState(
    initialId && initialToken ? { ticketId: initialId, token: initialToken } : null
  );
  const [lookupId, setLookupId] = useState(initialId);
  const [lookupToken, setLookupToken] = useState(initialToken);

  const [selectedChips, setSelectedChips] = useState(['BLANKET']);
  const [text, setText] = useState('');
  const [locationText, setLocationText] = useState('');
  const [coords, setCoords] = useState(null);
  const [gpsStatus, setGpsStatus] = useState(null);
  const [phone, setPhone] = useState('');
  const [displayName, setDisplayName] = useState('');
  const [formErr, setFormErr] = useState(null);
  const [actionMsg, setActionMsg] = useState(null);

  const createMutation = useMutation({
    mutationFn: (payload) => apiRequest('/v1/public/tickets', { method: 'POST', body: payload }),
    onSuccess: (data) => {
      setFormErr(null);
      setActionMsg(null);
      const next = { ticketId: data.ticket_id, token: data.tracking_token };
      setTracking(next);
      setLookupId(next.ticketId);
      setLookupToken(next.token);
      setSearchParams({ id: next.ticketId, token: next.token });
    },
    onError: (err) => setFormErr(err.message),
  });

  const statusQuery = useQuery({
    queryKey: ['public-ticket', tracking?.ticketId, tracking?.token],
    queryFn: () =>
      apiRequest(
        `/v1/public/tickets/${encodeURIComponent(tracking.ticketId)}?token=${encodeURIComponent(tracking.token)}`
      ),
    enabled: Boolean(tracking?.ticketId && tracking?.token),
    refetchInterval: 8000,
  });

  const confirmMutation = useMutation({
    mutationFn: (received) =>
      apiRequest(`/v1/public/tickets/${tracking.ticketId}/confirm`, {
        method: 'POST',
        body: { token: tracking.token, received },
      }),
    onSuccess: () => {
      setActionMsg('Thank you—confirmation recorded.');
      statusQuery.refetch();
    },
    onError: (err) => setFormErr(err.message),
  });

  const cancelMutation = useMutation({
    mutationFn: () =>
      apiRequest(`/v1/public/tickets/${tracking.ticketId}/cancel`, {
        method: 'POST',
        body: { token: tracking.token },
      }),
    onSuccess: () => {
      setActionMsg('Request cancelled.');
      statusQuery.refetch();
    },
    onError: (err) => setFormErr(err.message),
  });

  function toggleChip(chip) {
    setSelectedChips((prev) =>
      prev.includes(chip) ? prev.filter((c) => c !== chip) : [...prev, chip]
    );
  }

  function handleUseGps() {
    if (!navigator.geolocation) {
      setGpsStatus('Geolocation is not supported by this browser.');
      return;
    }
    setGpsStatus('Getting GPS location...');
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        const lat = Number(pos.coords.latitude.toFixed(5));
        const lon = Number(pos.coords.longitude.toFixed(5));
        setCoords({ lat, lon });
        setGpsStatus(`GPS captured: ${lat}, ${lon}`);
        if (!locationText.trim()) {
          setLocationText(`Near ${lat}, ${lon}`);
        }
      },
      (err) => {
        setGpsStatus(`GPS unavailable (${err.message}). Enter a landmark instead.`);
      },
      { enableHighAccuracy: true, timeout: 8000 }
    );
  }

  function handleSubmit(e) {
    e.preventDefault();
    setFormErr(null);
    const combinedText =
      text.trim() ||
      (selectedChips.length > 0
        ? `Need ${selectedChips.join(', ').toLowerCase()} at ${locationText.trim() || 'Ludhiana'}`
        : '');

    if (!combinedText) {
      setFormErr('Please describe what help you need or select at least one item.');
      return;
    }
    if (!locationText.trim() && !coords) {
      setFormErr('Please enter a street/landmark or use GPS.');
      return;
    }

    const body = {
      intent_hint: 'NEED',
      text: combinedText,
      keywords: selectedChips,
      location_text: locationText.trim() || undefined,
      lat: coords?.lat,
      lon: coords?.lon,
      phone: phone.trim() || undefined,
      display_name: displayName.trim() || undefined,
      language: 'en',
    };
    createMutation.mutate(body);
  }

  function handleLookup(e) {
    e.preventDefault();
    if (!lookupId.trim() || !lookupToken.trim()) return;
    setFormErr(null);
    setTracking({ ticketId: lookupId.trim(), token: lookupToken.trim() });
    setSearchParams({ id: lookupId.trim(), token: lookupToken.trim() });
  }

  const ticket = statusQuery.data;
  const currentStage = stageIndex(ticket?.status);

  return (
    <div className="landing">
      <div
        style={{
          background: '#0f172a',
          color: '#e2e8f0',
          fontSize: 12,
          textAlign: 'center',
          padding: '6px 12px',
        }}
      >
        No smartphone or data? Call{' '}
        <a href={`tel:${ENV.demoLineDial}`} style={{ color: '#fde68a', fontWeight: 700 }}>
          {ENV.demoLineDisplay}
        </a>{' '}
        • In an emergency, call 112
      </div>

      <header className="landing-nav">
        <div className="landing-nav-inner">
          <Link className="brand" to="/" style={{ textDecoration: 'none', color: 'inherit' }}>
            <span className="brand-mark">WH</span>
            <span>Winter Helpline</span>
          </Link>
          <div className="nav-actions">
            <Link className="nav-link" to="/">
              Home
            </Link>
            <Link className="btn btn-secondary" to="/login">
              NGO / Operator Sign In
            </Link>
          </div>
        </div>
      </header>

      <main className="container" style={{ maxWidth: 820 }}>
        <div className="card" style={{ marginBottom: 18 }}>
          <h1 style={{ marginTop: 0, marginBottom: 6, fontSize: 26 }}>Request Winter Help</h1>
          <p className="muted" style={{ marginTop: 0 }}>
            Submit a request on behalf of yourself or someone in need. No account is required.
          </p>

          {formErr && <div className="alert alert-error">{formErr}</div>}
          {actionMsg && <div className="alert alert-success">{actionMsg}</div>}

          {!tracking ? (
            <form onSubmit={handleSubmit}>
              <div className="field">
                <label>What is needed?</label>
                <div className="tabs">
                  {NEED_CHIPS.map((chip) => {
                    const active = selectedChips.includes(chip);
                    return (
                      <button
                        type="button"
                        key={chip}
                        className={`tab ${active ? 'active' : ''}`}
                        onClick={() => toggleChip(chip)}
                      >
                        {chip.replace('_', ' ')}
                      </button>
                    );
                  })}
                </div>
              </div>

              <div className="field">
                <label htmlFor="need-text">Describe the situation (Hindi or English)</label>
                <textarea
                  id="need-text"
                  rows={3}
                  value={text}
                  onChange={(e) => setText(e.target.value)}
                  placeholder="e.g. 2 people need blankets near Ludhiana Bus Stand gate 2"
                />
              </div>

              <div className="field">
                <label htmlFor="need-loc">Exact Location / Landmark</label>
                <div className="row-between">
                  <input
                    id="need-loc"
                    style={{ flex: 1 }}
                    value={locationText}
                    onChange={(e) => setLocationText(e.target.value)}
                    placeholder="e.g. Ludhiana Bus Stand, Clock Tower, Sarabha Nagar"
                  />
                  <button type="button" className="btn btn-secondary" onClick={handleUseGps}>
                    Use GPS
                  </button>
                </div>
                {gpsStatus && <span className="muted">{gpsStatus}</span>}
              </div>

              <div className="split-2">
                <div className="field">
                  <label htmlFor="need-phone">Contact Phone (optional, masked until NGO claims)</label>
                  <input
                    id="need-phone"
                    type="tel"
                    value={phone}
                    onChange={(e) => setPhone(e.target.value)}
                    placeholder="e.g. +919876543210"
                  />
                </div>
                <div className="field">
                  <label htmlFor="need-name">Name (optional)</label>
                  <input
                    id="need-name"
                    value={displayName}
                    onChange={(e) => setDisplayName(e.target.value)}
                    placeholder="Caller or contact name"
                  />
                </div>
              </div>

              <button
                type="submit"
                className="btn btn-primary btn-lg"
                style={{ width: '100%', marginTop: 6 }}
                disabled={createMutation.isPending}
              >
                {createMutation.isPending ? 'Submitting...' : 'Send Help Request'}
              </button>
            </form>
          ) : (
            <div>
              <div className="row-between" style={{ marginBottom: 12 }}>
                <div>
                  <strong>Ticket ID:</strong> <code>{tracking.ticketId}</code>
                  <div className="muted" style={{ marginTop: 2 }}>
                    Tracking Token: <code>{tracking.token}</code> (save to check status later)
                  </div>
                </div>
                <button
                  className="btn btn-secondary"
                  onClick={() => {
                    setTracking(null);
                    setSearchParams({});
                  }}
                >
                  New Request
                </button>
              </div>

              {statusQuery.isLoading && <div className="card">Checking status...</div>}
              {statusQuery.error && <div className="alert alert-error">{statusQuery.error.message}</div>}

              {ticket && (
                <div className="card" style={{ background: 'var(--bg)' }}>
                  {ticket.show_112_notice && (
                    <div className="alert alert-error" style={{ fontWeight: 700 }}>
                      Life-threatening emergency detected. Please call 112 now.
                    </div>
                  )}

                  <div className="row-between" style={{ marginBottom: 10 }}>
                    <div className="badges">
                      <span className="badge">{ticket.status}</span>
                      {ticket.demo && <span className="badge badge-demo">DEMO DATA</span>}
                    </div>
                    <span className="muted">Checks every 8s</span>
                  </div>

                  <p style={{ margin: '6px 0 14px', fontWeight: 600 }}>{ticket.message}</p>

                  {/* 4-Stage Timeline */}
                  <div className="split-2" style={{ gridTemplateColumns: 'repeat(4, 1fr)', marginBottom: 14 }}>
                    {STAGE_STEPS.map((st, idx) => {
                      const done = idx <= currentStage && ticket.status !== 'CANCELLED' && ticket.status !== 'CLOSED_NO_MATCH';
                      return (
                        <div
                          key={st.key}
                          style={{
                            padding: '8px 10px',
                            borderRadius: 10,
                            border: '1px solid var(--border)',
                            background: done ? 'var(--ngo-soft)' : '#fff',
                            color: done ? 'var(--ngo)' : 'var(--muted)',
                            fontWeight: 700,
                            fontSize: 12,
                            textAlign: 'center',
                          }}
                        >
                          {idx + 1}. {st.label}
                        </div>
                      );
                    })}
                  </div>

                  {ticket.helper_name && (
                    <p style={{ margin: '6px 0' }}>
                      <strong>Assigned NGO:</strong> {ticket.helper_name}
                    </p>
                  )}
                  {ticket.helper_phone && (
                    <div className="alert alert-success" style={{ marginTop: 8 }}>
                      <span>
                        <strong>Assigned Helper Mobile:</strong>{' '}
                        <a href={`tel:${ticket.helper_phone}`}>{ticket.helper_phone}</a> (reaching soon)
                      </span>
                    </div>
                  )}

                  <div className="nav-actions" style={{ marginTop: 12 }}>
                    {(ticket.status === 'ARRANGED' || ticket.status === 'RESOLVED') && !ticket.recipient_confirmed && (
                      <button
                        className="btn btn-primary"
                        disabled={confirmMutation.isPending}
                        onClick={() => confirmMutation.mutate(true)}
                      >
                        Confirm Help Received
                      </button>
                    )}
                    {!['RESOLVED', 'CANCELLED', 'CLOSED_NO_MATCH'].includes(ticket.status) && (
                      <button
                        className="btn btn-secondary"
                        disabled={cancelMutation.isPending}
                        onClick={() => cancelMutation.mutate()}
                      >
                        Cancel Request
                      </button>
                    )}
                  </div>
                </div>
              )}
            </div>
          )}
        </div>

        {/* Manual Track by ID */}
        <div className="card">
          <h3 style={{ marginTop: 0, marginBottom: 8, fontSize: 16 }}>Already have a Ticket ID &amp; Token?</h3>
          <form className="split-2" onSubmit={handleLookup}>
            <input
              placeholder="Ticket ID (e.g. 01MA...)"
              value={lookupId}
              onChange={(e) => setLookupId(e.target.value)}
            />
            <div className="row-between">
              <input
                style={{ flex: 1 }}
                placeholder="Tracking token"
                value={lookupToken}
                onChange={(e) => setLookupToken(e.target.value)}
              />
              <button type="submit" className="btn btn-secondary">
                Track
              </button>
            </div>
          </form>
        </div>
      </main>
    </div>
  );
}
