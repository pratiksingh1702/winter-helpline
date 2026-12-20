import React, { useEffect, useRef, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { apiRequest } from '../api/client';
import { useAuth } from '../auth/AuthContext';
import NearbyMap from '../components/NearbyMap';

function formatAge(iso) {
  if (!iso) return '—';
  const secs = Math.max(0, Math.floor((Date.now() - new Date(iso).getTime()) / 1000));
  if (secs < 60) return `${secs}s ago`;
  const mins = Math.floor(secs / 60);
  if (mins < 60) return `${mins}m ago`;
  return `${Math.floor(mins / 60)}h ${mins % 60}m ago`;
}

export default function NgoDashboard({ TopBar }) {
  const { party, refreshMe } = useAuth();
  const qc = useQueryClient();
  const [tab, setTab] = useState('nearby');
  const [selectedId, setSelectedId] = useState(null);
  const [newIds, setNewIds] = useState(new Set());
  const [showNewBanner, setShowNewBanner] = useState(false);
  const [helperPhone, setHelperPhone] = useState('');
  const [actionMsg, setActionMsg] = useState(null);
  const [actionErr, setActionErr] = useState(null);
  const seenIdsRef = useRef(null);

  const nearbyQuery = useQuery({
    queryKey: ['ngo', 'nearby'],
    queryFn: () => apiRequest('/v1/ngo/tickets?scope=nearby'),
    refetchInterval: 10000,
  });

  const claimedQuery = useQuery({
    queryKey: ['ngo', 'claimed'],
    queryFn: () => apiRequest('/v1/ngo/tickets?scope=claimed'),
    refetchInterval: 10000,
  });

  const offersQuery = useQuery({
    queryKey: ['ngo', 'offers'],
    queryFn: () => apiRequest('/v1/ngo/offers/nearby'),
  });

  const detailQuery = useQuery({
    queryKey: ['ngo', 'ticket', selectedId],
    queryFn: () => apiRequest(`/v1/ngo/tickets/${selectedId}`),
    enabled: Boolean(selectedId),
  });

  const nearbyTickets = nearbyQuery.data?.tickets || [];
  const claimedTickets = claimedQuery.data?.tickets || [];
  const offers = offersQuery.data?.offers || [];

  // Detect newly arrived tickets on 10s poll
  useEffect(() => {
    if (!nearbyQuery.data) return;
    const ids = nearbyTickets.map((t) => t.ticket_id);
    if (seenIdsRef.current === null) {
      seenIdsRef.current = new Set(ids);
      return;
    }
    const fresh = ids.filter((id) => !seenIdsRef.current.has(id));
    if (fresh.length > 0) {
      setNewIds((prev) => new Set([...prev, ...fresh]));
      setShowNewBanner(true);
      fresh.forEach((id) => seenIdsRef.current.add(id));
    }
  }, [nearbyQuery.data, nearbyTickets]);

  const availMutation = useMutation({
    mutationFn: (available) => apiRequest('/v1/ngo/availability', { method: 'PATCH', body: { available } }),
    onSuccess: async () => {
      setActionErr(null);
      await refreshMe();
    },
    onError: (err) => setActionErr(err.message),
  });

  const claimMutation = useMutation({
    mutationFn: (ticketId) => apiRequest(`/v1/ngo/tickets/${ticketId}/claim`, { method: 'POST', body: {} }),
    onSuccess: async (_, ticketId) => {
      setActionErr(null);
      setActionMsg('Ticket claimed. Full caller details unlocked.');
      await Promise.all([
        qc.invalidateQueries({ queryKey: ['ngo', 'nearby'] }),
        qc.invalidateQueries({ queryKey: ['ngo', 'claimed'] }),
        qc.invalidateQueries({ queryKey: ['ngo', 'ticket', ticketId] }),
      ]);
      setTab('claimed');
      setSelectedId(ticketId);
    },
    onError: (err) => {
      setActionMsg(null);
      if (err.status === 409) {
        setActionErr('Already claimed by another NGO.');
      } else {
        setActionErr(err.message);
      }
      qc.invalidateQueries({ queryKey: ['ngo', 'nearby'] });
    },
  });

  const statusMutation = useMutation({
    mutationFn: ({ ticketId, status }) =>
      apiRequest(`/v1/ngo/tickets/${ticketId}/status`, {
        method: 'POST',
        body: {
          status,
          ...(helperPhone.trim() ? { helper_phone: helperPhone.trim() } : {}),
        },
      }),
    onSuccess: async (_, vars) => {
      setActionErr(null);
      setActionMsg(`Ticket marked ${vars.status}.`);
      await Promise.all([
        qc.invalidateQueries({ queryKey: ['ngo', 'claimed'] }),
        qc.invalidateQueries({ queryKey: ['ngo', 'ticket', vars.ticketId] }),
      ]);
    },
    onError: (err) => {
      setActionMsg(null);
      setActionErr(err.message);
    },
  });

  const acceptOfferMutation = useMutation({
    mutationFn: (offerId) => apiRequest(`/v1/ngo/offers/${offerId}/accept`, { method: 'POST', body: {} }),
    onSuccess: () => {
      setActionErr(null);
      setActionMsg('Offer accepted.');
      qc.invalidateQueries({ queryKey: ['ngo', 'offers'] });
    },
    onError: (err) => setActionErr(err.message),
  });

  const fulfillOfferMutation = useMutation({
    mutationFn: (offerId) => apiRequest(`/v1/ngo/offers/${offerId}/fulfilled`, { method: 'POST', body: {} }),
    onSuccess: () => {
      setActionErr(null);
      setActionMsg('Offer marked fulfilled.');
      qc.invalidateQueries({ queryKey: ['ngo', 'offers'] });
    },
    onError: (err) => setActionErr(err.message),
  });

  const isAvailable = party?.available !== false;
  const selectedTicket =
    detailQuery.data?.ticket ||
    claimedTickets.find((t) => t.ticket_id === selectedId) ||
    nearbyTickets.find((t) => t.ticket_id === selectedId);

  return (
    <div>
      <TopBar title={party?.name || 'NGO Dashboard'} />
      <main className="container">
        {/* Availability + Tabs */}
        <div className="toolbar">
          <div className="tabs">
            <button className={`tab ${tab === 'nearby' ? 'active' : ''}`} onClick={() => setTab('nearby')}>
              Nearby requests ({nearbyTickets.length})
            </button>
            <button className={`tab ${tab === 'claimed' ? 'active' : ''}`} onClick={() => setTab('claimed')}>
              My claimed tickets ({claimedTickets.length})
            </button>
            <button className={`tab ${tab === 'offers' ? 'active' : ''}`} onClick={() => setTab('offers')}>
              Donor offers ({offers.length})
            </button>
          </div>
          <div className="nav-actions">
            <label className="avail-toggle">
              <input
                type="checkbox"
                checked={isAvailable}
                disabled={availMutation.isPending}
                onChange={(e) => availMutation.mutate(e.target.checked)}
              />
              <span>{isAvailable ? 'Available' : 'Paused'}</span>
            </label>
            <span className="muted">Checks every 10s</span>
          </div>
        </div>

        {showNewBanner && (
          <div className="alert alert-info">
            <span>New request received in nearby list.</span>
            <button className="btn btn-secondary" onClick={() => setShowNewBanner(false)}>
              Dismiss
            </button>
          </div>
        )}
        {actionMsg && <div className="alert alert-success">{actionMsg}</div>}
        {actionErr && <div className="alert alert-error">{actionErr}</div>}

        {tab === 'nearby' && (
          <div className="split-grid">
            <div>
              {nearbyQuery.isLoading && <div className="card">Loading nearby requests...</div>}
              {nearbyQuery.error && <div className="alert alert-error">{nearbyQuery.error.message}</div>}
              {!nearbyQuery.isLoading && !nearbyQuery.error && nearbyTickets.length === 0 && (
                <div className="card muted">No nearby open requests right now.</div>
              )}
              <div className="list-stack">
                {nearbyTickets.map((t) => {
                  const isNew = newIds.has(t.ticket_id);
                  const isSel = selectedId === t.ticket_id;
                  return (
                    <div
                      key={t.ticket_id}
                      className={`card clickable ${isSel ? 'selected' : ''} ${isNew ? 'highlight-new' : ''}`}
                      onClick={() => {
                        setSelectedId(t.ticket_id);
                        setActionMsg(null);
                        setActionErr(null);
                      }}
                    >
                      <div className="row-between">
                        <strong>
                          {t.need_type || 'NEED'} — {t.location_text || 'Area pending'}
                        </strong>
                        <div className="badges">
                          {isNew && <span className="badge badge-new">NEW</span>}
                          <span className="badge">{t.status}</span>
                          {t.demo && <span className="badge badge-demo">DEMO DATA</span>}
                        </div>
                      </div>
                      <p className="muted" style={{ margin: '6px 0 0' }}>
                        Urgency: {t.urgency} • {formatAge(t.created_at)} • Phone:{' '}
                        {t.caller_phone_masked || 'Hidden until claimed'}
                      </p>
                      {t.approx_lat != null && (
                        <p className="muted" style={{ margin: '4px 0 0' }}>
                          Approx area: {t.approx_lat}, {t.approx_lon}
                        </p>
                      )}
                    </div>
                  );
                })}
              </div>
            </div>

            <div className="right-pane">
              <NearbyMap tickets={nearbyTickets} selectedId={selectedId} onSelect={setSelectedId} />
              {selectedTicket && (
                <TicketDetailCard
                  ticket={selectedTicket}
                  helperPhone={helperPhone}
                  onHelperPhoneChange={setHelperPhone}
                  onClaim={() => claimMutation.mutate(selectedTicket.ticket_id)}
                  onStatus={(status) => statusMutation.mutate({ ticketId: selectedTicket.ticket_id, status })}
                  busy={claimMutation.isPending || statusMutation.isPending}
                />
              )}
            </div>
          </div>
        )}

        {tab === 'claimed' && (
          <div className="split-grid">
            <div className="list-stack">
              {claimedQuery.isLoading && <div className="card">Loading claimed tickets...</div>}
              {claimedQuery.error && <div className="alert alert-error">{claimedQuery.error.message}</div>}
              {!claimedQuery.isLoading && claimedTickets.length === 0 && (
                <div className="card muted">You have not claimed any tickets yet.</div>
              )}
              {claimedTickets.map((t) => (
                <div
                  key={t.ticket_id}
                  className={`card clickable ${selectedId === t.ticket_id ? 'selected' : ''}`}
                  onClick={() => setSelectedId(t.ticket_id)}
                >
                  <div className="row-between">
                    <strong>
                      {t.need_type || 'NEED'} — {t.location_text || 'Ludhiana'}
                    </strong>
                    <div className="badges">
                      <span className="badge">{t.status}</span>
                      {t.demo && <span className="badge badge-demo">DEMO DATA</span>}
                    </div>
                  </div>
                  <p className="muted" style={{ margin: '6px 0 0' }}>
                    Caller Phone: {t.caller_phone || 'Not provided'} • {formatAge(t.created_at)}
                  </p>
                </div>
              ))}
            </div>
            <div>
              {selectedTicket ? (
                <TicketDetailCard
                  ticket={selectedTicket}
                  helperPhone={helperPhone}
                  onHelperPhoneChange={setHelperPhone}
                  onClaim={() => claimMutation.mutate(selectedTicket.ticket_id)}
                  onStatus={(status) => statusMutation.mutate({ ticketId: selectedTicket.ticket_id, status })}
                  busy={claimMutation.isPending || statusMutation.isPending}
                />
              ) : (
                <div className="card muted">Select a claimed ticket to update its status.</div>
              )}
            </div>
          </div>
        )}

        {tab === 'offers' && (
          <div>
            {offersQuery.isLoading && <div className="card">Loading donor offers...</div>}
            {offersQuery.error && <div className="alert alert-error">{offersQuery.error.message}</div>}
            {!offersQuery.isLoading && offers.length === 0 && (
              <div className="card muted">No nearby donor offers right now.</div>
            )}
            <div className="list-stack">
              {offers.map((o) => (
                <div key={o.offer_id} className="card row-between">
                  <div>
                    <div className="badges" style={{ marginBottom: 4 }}>
                      <span className="badge">{o.status}</span>
                      {o.demo && <span className="badge badge-demo">DEMO DATA</span>}
                    </div>
                    <strong>
                      {o.quantity}x {o.item_type} — {o.location_text}
                    </strong>
                    {o.donor_contact && <p className="muted">Donor contact: {o.donor_contact}</p>}
                  </div>
                  <div className="nav-actions">
                    {o.status === 'OPEN' && (
                      <button
                        className="btn btn-primary"
                        disabled={acceptOfferMutation.isPending}
                        onClick={() => acceptOfferMutation.mutate(o.offer_id)}
                      >
                        Accept
                      </button>
                    )}
                    {o.status === 'ACCEPTED' && (
                      <button
                        className="btn btn-primary"
                        disabled={fulfillOfferMutation.isPending}
                        onClick={() => fulfillOfferMutation.mutate(o.offer_id)}
                      >
                        Mark Fulfilled
                      </button>
                    )}
                  </div>
                </div>
              ))}
            </div>
          </div>
        )}
      </main>
    </div>
  );
}

function TicketDetailCard({ ticket, helperPhone, onHelperPhoneChange, onClaim, onStatus, busy }) {
  const isClaimed = Boolean(ticket.caller_phone !== undefined || ticket.status === 'CLAIMED' || ticket.status === 'ARRANGED' || ticket.status === 'RESOLVED');
  const canClaim = ['TRIAGED', 'MATCHING', 'NOTIFIED', 'ESCALATED'].includes(ticket.status);

  return (
    <div className="card" style={{ marginTop: 14 }}>
      <div className="row-between">
        <h4 style={{ margin: 0 }}>Ticket {ticket.ticket_id.slice(0, 12)}…</h4>
        <div className="badges">
          <span className="badge">{ticket.status}</span>
          {ticket.demo && <span className="badge badge-demo">DEMO DATA</span>}
        </div>
      </div>
      <p style={{ margin: '8px 0 4px' }}>
        <strong>Need:</strong> {ticket.need_type || 'UNKNOWN'} • <strong>Urgency:</strong> {ticket.urgency}
      </p>
      <p style={{ margin: '4px 0' }}>
        <strong>Location:</strong> {ticket.location_text || '—'}
      </p>
      {ticket.summary_en && (
        <p className="muted" style={{ margin: '6px 0' }}>
          {ticket.summary_en}
        </p>
      )}
      {isClaimed ? (
        <div className="claimed-box">
          <p style={{ margin: '4px 0' }}>
            <strong>Caller Phone:</strong> {ticket.caller_phone || 'Not provided'}
          </p>
          {ticket.caller_display_name && (
            <p style={{ margin: '4px 0' }}>
              <strong>Caller Name:</strong> {ticket.caller_display_name}
            </p>
          )}
          {ticket.lat != null && (
            <p style={{ margin: '4px 0' }}>
              <strong>Exact Coordinates:</strong> {ticket.lat}, {ticket.lon}
            </p>
          )}
          {(ticket.status === 'CLAIMED' || ticket.status === 'ARRANGED') && (
            <div style={{ marginTop: 12 }}>
              <div className="field">
                <label htmlFor="helper-phone">Assigned Helper Mobile (optional)</label>
                <input
                  id="helper-phone"
                  type="tel"
                  value={helperPhone}
                  onChange={(e) => onHelperPhoneChange(e.target.value)}
                  placeholder="e.g. +919876543210"
                />
              </div>
              <div className="nav-actions">
                {ticket.status === 'CLAIMED' && (
                  <button className="btn btn-secondary" disabled={busy} onClick={() => onStatus('ARRANGED')}>
                    Mark ARRANGED
                  </button>
                )}
                <button className="btn btn-primary" disabled={busy} onClick={() => onStatus('RESOLVED')}>
                  Mark RESOLVED
                </button>
              </div>
            </div>
          )}
        </div>
      ) : (
        canClaim && (
          <button className="btn btn-primary" style={{ marginTop: 10 }} disabled={busy} onClick={onClaim}>
            {busy ? 'Claiming...' : 'Claim Request'}
          </button>
        )
      )}
    </div>
  );
}
