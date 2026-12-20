import React, { useEffect, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { apiRequest } from '../api/client';

const BUCKETS = [
  ['life_threatening', '112 / Life-Threatening'],
  ['needs_details', 'Missed Calls (Needs Details)'],
  ['unclear', 'Unclear / Review'],
  ['escalated', 'Escalated (Unclaimed SLA)'],
  ['claimed_no_progress', 'Claimed — No Progress'],
];

const NEED_TYPES = ['BLANKET', 'FOOD', 'SHELTER', 'MEDICAL', 'CLOTHING', 'HEATING_FUEL', 'OTHER'];
const URGENCIES = ['LOW', 'MEDIUM', 'HIGH', 'LIFE_THREATENING'];
const KNOWN_SPOTS = {
  'ludhiana bus stand': [30.8975, 75.8446],
  'bus stand': [30.8975, 75.8446],
  'sarabha nagar': [30.8856, 75.8225],
  'clock tower': [30.9112, 75.8533],
  'model town': [30.8852, 75.8435],
  'railway station': [30.9126, 75.8481],
  'fountain chowk': [30.9038, 75.8407],
  dmc: [30.9102, 75.8147],
  cmc: [30.9107, 75.8622],
};

function resolveKnownCoords(text) {
  const lower = (text || '').trim().toLowerCase();
  for (const [key, coords] of Object.entries(KNOWN_SPOTS)) {
    if (lower.includes(key)) return coords;
  }
  return null;
}

export default function OperatorConsole({ TopBar }) {
  const qc = useQueryClient();
  const [bucketKey, setBucketKey] = useState('unclear');
  const [selectedId, setSelectedId] = useState(null);
  const [msg, setMsg] = useState(null);
  const [err, setErr] = useState(null);

  const [editForm, setEditForm] = useState({
    need_type: 'BLANKET',
    location_text: '',
    people_count: '',
    urgency: 'MEDIUM',
  });

  const queueQuery = useQuery({
    queryKey: ['operator', 'queue'],
    queryFn: () => apiRequest('/v1/operator/queue'),
    refetchInterval: 10000,
  });

  const partiesQuery = useQuery({
    queryKey: ['operator', 'parties', 'PENDING'],
    queryFn: () => apiRequest('/v1/operator/parties?status=PENDING'),
  });

  const detailQuery = useQuery({
    queryKey: ['operator', 'ticket', selectedId],
    queryFn: () => apiRequest(`/v1/operator/tickets/${selectedId}`),
    enabled: Boolean(selectedId),
  });

  const buckets = queueQuery.data?.buckets || {};
  const activeItems = buckets[bucketKey] || [];
  const pendingParties = partiesQuery.data?.parties || [];
  const detailTicket = detailQuery.data?.ticket || activeItems.find((t) => t.ticket_id === selectedId);

  useEffect(() => {
    if (!detailTicket) return;
    setEditForm({
      need_type: detailTicket.need_type || 'BLANKET',
      location_text: detailTicket.location_text || '',
      people_count: detailTicket.people_count != null ? String(detailTicket.people_count) : '',
      urgency: detailTicket.urgency || 'MEDIUM',
    });
  }, [detailTicket?.ticket_id, detailTicket?.updated_at]);

  const patchMutation = useMutation({
    mutationFn: ({ tid, body }) =>
      apiRequest(`/v1/operator/tickets/${tid}`, { method: 'PATCH', body }),
    onSuccess: async (_, vars) => {
      setErr(null);
      setMsg('Ticket fields saved.');
      await Promise.all([
        qc.invalidateQueries({ queryKey: ['operator', 'queue'] }),
        qc.invalidateQueries({ queryKey: ['operator', 'ticket', vars.tid] }),
      ]);
    },
    onError: (e) => setErr(e.message),
  });

  const consentMutation = useMutation({
    mutationFn: ({ tid, val }) =>
      apiRequest(`/v1/operator/tickets/${tid}/consent`, {
        method: 'POST',
        body: { consent_recorded: val },
      }),
    onSuccess: async (_, vars) => {
      setErr(null);
      setMsg('Consent updated.');
      await Promise.all([
        qc.invalidateQueries({ queryKey: ['operator', 'queue'] }),
        qc.invalidateQueries({ queryKey: ['operator', 'ticket', vars.tid] }),
      ]);
    },
    onError: (e) => setErr(e.message),
  });

  const startMatchingMutation = useMutation({
    mutationFn: (tid) =>
      apiRequest(`/v1/operator/tickets/${tid}/start-matching`, {
        method: 'POST',
        body: { sla_scale: 0.1 },
      }),
    onSuccess: async (_, tid) => {
      setErr(null);
      setMsg('Started matching for ticket.');
      await Promise.all([
        qc.invalidateQueries({ queryKey: ['operator', 'queue'] }),
        qc.invalidateQueries({ queryKey: ['operator', 'ticket', tid] }),
      ]);
    },
    onError: (e) => setErr(e.message),
  });

  const closeNoMatchMutation = useMutation({
    mutationFn: (tid) =>
      apiRequest(`/v1/operator/tickets/${tid}/close-no-match`, { method: 'POST', body: {} }),
    onSuccess: async () => {
      setErr(null);
      setMsg('Ticket closed (no match).');
      await qc.invalidateQueries({ queryKey: ['operator', 'queue'] });
    },
    onError: (e) => setErr(e.message),
  });

  const partyDecisionMutation = useMutation({
    mutationFn: ({ partyId, approve }) =>
      apiRequest(`/v1/operator/parties/${partyId}/${approve ? 'approve' : 'reject'}`, {
        method: 'POST',
        body: {},
      }),
    onSuccess: async (_, vars) => {
      setErr(null);
      setMsg(`NGO ${vars.approve ? 'approved' : 'rejected'}.`);
      await qc.invalidateQueries({ queryKey: ['operator', 'parties', 'PENDING'] });
    },
    onError: (e) => setErr(e.message),
  });

  return (
    <div>
      <TopBar title="Operator Console" />
      <main className="container">
        <div className="alert alert-info">
          <span>
            <strong>Callback Consent Script:</strong> "This call may be recorded to help arrange assistance."
          </span>
          <span className="muted">Checks every 10s</span>
        </div>

        {msg && <div className="alert alert-success">{msg}</div>}
        {err && <div className="alert alert-error">{err}</div>}

        {/* Pending NGO Approvals */}
        <section style={{ marginBottom: 22 }}>
          <h3 style={{ margin: '0 0 10px' }}>Pending NGO Approvals ({pendingParties.length})</h3>
          {partiesQuery.isLoading && <div className="card">Loading NGO applications...</div>}
          {partiesQuery.error && <div className="alert alert-error">{partiesQuery.error.message}</div>}
          {!partiesQuery.isLoading && pendingParties.length === 0 && (
            <div className="card muted">No pending NGO applications.</div>
          )}
          <div className="list-stack">
            {pendingParties.map((p) => (
              <div key={p.party_id} className="card row-between">
                <div>
                  <div className="badges" style={{ marginBottom: 4 }}>
                    <span className="badge">{p.verification_status}</span>
                    {p.demo && <span className="badge badge-demo">DEMO DATA</span>}
                  </div>
                  <strong>{p.name}</strong>
                  <p className="muted" style={{ margin: '4px 0 0' }}>
                    {p.org_registration_info || 'No registration info'}
                  </p>
                </div>
                <div className="nav-actions">
                  <button
                    className="btn btn-secondary"
                    disabled={partyDecisionMutation.isPending}
                    onClick={() => partyDecisionMutation.mutate({ partyId: p.party_id, approve: false })}
                  >
                    Reject
                  </button>
                  <button
                    className="btn btn-primary"
                    disabled={partyDecisionMutation.isPending}
                    onClick={() => partyDecisionMutation.mutate({ partyId: p.party_id, approve: true })}
                  >
                    Approve
                  </button>
                </div>
              </div>
            ))}
          </div>
        </section>

        {/* Queue Buckets */}
        <div className="tabs" style={{ marginBottom: 14 }}>
          {BUCKETS.map(([key, label]) => (
            <button
              key={key}
              className={`tab ${bucketKey === key ? 'active' : ''}`}
              onClick={() => {
                setBucketKey(key);
                setSelectedId(null);
              }}
            >
              {label} ({(buckets[key] || []).length})
            </button>
          ))}
        </div>

        <div className="split-grid">
          <div className="list-stack">
            {queueQuery.isLoading && <div className="card">Loading queue...</div>}
            {queueQuery.error && <div className="alert alert-error">{queueQuery.error.message}</div>}
            {!queueQuery.isLoading && activeItems.length === 0 && (
              <div className="card muted">No tickets in this bucket.</div>
            )}
            {activeItems.map((t) => (
              <div
                key={t.ticket_id}
                className={`card clickable ${selectedId === t.ticket_id ? 'selected' : ''}`}
                onClick={() => setSelectedId(t.ticket_id)}
              >
                <div className="row-between">
                  <strong>
                    {t.need_type || 'UNKNOWN'} — {t.location_text || 'Location missing'}
                  </strong>
                  <div className="badges">
                    <span className="badge">{t.status}</span>
                    {t.demo && <span className="badge badge-demo">DEMO DATA</span>}
                  </div>
                </div>
                <p className="muted" style={{ margin: '6px 0 0' }}>
                  Urgency: {t.urgency} • Channel: {t.channel} • Phone: {t.caller_phone || 'N/A'}
                </p>
                {t.operator_note && (
                  <p className="muted" style={{ margin: '4px 0 0', color: '#d97706' }}>
                    Note: {t.operator_note}
                  </p>
                )}
              </div>
            ))}
          </div>

          <div>
            {!detailTicket ? (
              <div className="card muted">Select a ticket to edit details, record consent, or start matching.</div>
            ) : (
              <div className="card">
                <div className="row-between">
                  <h4 style={{ margin: 0 }}>Ticket {detailTicket.ticket_id.slice(0, 12)}…</h4>
                  <div className="badges">
                    <span className="badge">{detailTicket.status}</span>
                    {detailTicket.demo && <span className="badge badge-demo">DEMO DATA</span>}
                  </div>
                </div>
                {detailTicket.summary_en && <p className="muted">{detailTicket.summary_en}</p>}

                <div className="field">
                  <label htmlFor="op-need">Need Type</label>
                  <select
                    id="op-need"
                    value={editForm.need_type}
                    onChange={(e) => setEditForm({ ...editForm, need_type: e.target.value })}
                  >
                    {NEED_TYPES.map((nt) => (
                      <option key={nt} value={nt}>
                        {nt}
                      </option>
                    ))}
                  </select>
                </div>

                <div className="field">
                  <label htmlFor="op-loc">Location Text</label>
                  <input
                    id="op-loc"
                    value={editForm.location_text}
                    onChange={(e) => setEditForm({ ...editForm, location_text: e.target.value })}
                    placeholder="e.g. Ludhiana Bus Stand"
                  />
                </div>

                <div className="split-2">
                  <div className="field">
                    <label htmlFor="op-people">People Count</label>
                    <input
                      id="op-people"
                      type="number"
                      min="1"
                      value={editForm.people_count}
                      onChange={(e) => setEditForm({ ...editForm, people_count: e.target.value })}
                    />
                  </div>
                  <div className="field">
                    <label htmlFor="op-urgency">Urgency</label>
                    <select
                      id="op-urgency"
                      value={editForm.urgency}
                      onChange={(e) => setEditForm({ ...editForm, urgency: e.target.value })}
                    >
                      {URGENCIES.map((u) => (
                        <option key={u} value={u}>
                          {u}
                        </option>
                      ))}
                    </select>
                  </div>
                </div>

                <div className="nav-actions" style={{ marginBottom: 14 }}>
                  <button
                    className="btn btn-secondary"
                    disabled={patchMutation.isPending}
                    onClick={() => {
                      const loc = editForm.location_text.trim();
                      const coords = resolveKnownCoords(loc);
                      patchMutation.mutate({
                        tid: detailTicket.ticket_id,
                        body: {
                          need_type: editForm.need_type,
                          location_text: loc,
                          urgency: editForm.urgency,
                          ...(editForm.people_count ? { people_count: Number(editForm.people_count) } : {}),
                          ...(coords ? { lat: coords[0], lon: coords[1] } : {}),
                        },
                      });
                    }}
                  >
                    Save Edits
                  </button>

                  <label className="avail-toggle">
                    <input
                      type="checkbox"
                      checked={detailTicket.consent_recorded === true}
                      disabled={consentMutation.isPending}
                      onChange={(e) =>
                        consentMutation.mutate({ tid: detailTicket.ticket_id, val: e.target.checked })
                      }
                    />
                    <span>Consent Recorded</span>
                  </label>
                </div>

                <div className="nav-actions">
                  {(detailTicket.status === 'UNCLEAR' || detailTicket.status === 'NEEDS_DETAILS') && (
                    <button
                      className="btn btn-primary"
                      disabled={startMatchingMutation.isPending}
                      onClick={() => startMatchingMutation.mutate(detailTicket.ticket_id)}
                    >
                      Start Matching
                    </button>
                  )}
                  {detailTicket.status === 'ESCALATED' && (
                    <button
                      className="btn btn-danger"
                      disabled={closeNoMatchMutation.isPending}
                      onClick={() => closeNoMatchMutation.mutate(detailTicket.ticket_id)}
                    >
                      Close No-Match
                    </button>
                  )}
                </div>
              </div>
            )}
          </div>
        </div>
      </main>
    </div>
  );
}
