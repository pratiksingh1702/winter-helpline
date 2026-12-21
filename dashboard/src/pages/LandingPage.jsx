import React from 'react';
import { Link } from 'react-router-dom';
import { useAuth } from '../auth/AuthContext';
import { ENV } from '../config/env';

const STEPS = [
  {
    num: '01',
    title: 'Call or Open the App',
    desc: 'Callers without a smartphone dial our helpline number and hear a Hindi/English greeting. App users submit voice, text, or a map pin.',
  },
  {
    num: '02',
    title: 'Transcribe & Extract',
    desc: 'Recordings upload to Amazon S3 and Amazon Transcribe (hi-IN / en-IN), then extract structured need, urgency, and location.',
  },
  {
    num: '03',
    title: 'Deterministic Safety Rules',
    desc: 'Python rules enforce 112 emergency detection, city-only location holds, and a 35 km service-area geofence before dispatch.',
  },
  {
    num: '04',
    title: 'Timed NGO Dispatch',
    desc: 'AWS Step Functions notifies nearby approved NGOs in Wave 1 and Wave 2 over a 10-minute dispatch window.',
  },
  {
    num: '05',
    title: 'Atomic Claim Lock',
    desc: 'Before claiming, NGOs see masked contact and approximate area. First NGO to claim wins atomically (409 on concurrent claims).',
  },
  {
    num: '06',
    title: 'Callback & PII Purge',
    desc: 'Claiming unlocks caller contact for that NGO to call back. After closure, Step Functions purges caller PII from DynamoDB and S3.',
  },
];

const PILLARS = [
  {
    tag: 'Phone-First Access',
    title: 'Built for feature phones',
    desc: 'No app install or mobile data required for the caller. Unanswered or unclear calls route to a human operator queue.',
  },
  {
    tag: 'Human in the Loop',
    title: 'AI proposes, rules & humans decide',
    desc: 'City-only locations, out-of-area requests, and 112 emergencies are checked deterministically and reviewed by an operator.',
  },
  {
    tag: 'Privacy by Design',
    title: 'Masked until claimed, purged after',
    desc: 'Only the claiming NGO sees the caller phone and exact coordinates. Audio, transcripts, and PII are deleted after resolution.',
  },
];

export default function LandingPage() {
  const { isAuthenticated, isOperator, isNgo } = useAuth();
  const portalPath = isAuthenticated ? (isOperator ? '/operator' : isNgo ? '/ngo' : '/login') : '/login';
  const portalLabel = isAuthenticated ? 'Open Dashboard' : 'NGO & Operator Sign In';

  return (
    <div className="landing">
      <header className="landing-nav">
        <div className="landing-nav-inner">
          <div className="brand">
            <span className="brand-mark">WH</span>
            <span>Winter Helpline</span>
          </div>
          <nav className="nav-actions">
            <a className="nav-link" href="#how-it-works">
              How it works
            </a>
            <a className="nav-link" href="#architecture">
              AWS Stack
            </a>
            <Link className="btn btn-secondary" to="/request">
              I Need Help
            </Link>
            <Link className="btn btn-primary" to={portalPath}>
              {portalLabel}
            </Link>
          </nav>
        </div>
      </header>

      <section className="hero-section">
        <div className="hero-inner">
          <div className="hero-copy">
            <div className="hero-pill">Voice-First Winter Aid Dispatch • Built on AWS</div>
            <h1 className="hero-title">
              Help in winter shouldn&apos;t require a smartphone.
            </h1>
            <p className="hero-sub">
              Winter Helpline connects people in cold-weather distress—whether they dial from a
              basic phone or use the Flutter app—to nearby approved NGOs with masked privacy,
              atomic claim locking, and human-in-the-loop safety checks.
            </p>
            <div className="hero-actions">
              <Link className="btn btn-primary btn-lg" to="/request">
                I Need Help (Web Form)
              </Link>
              <Link className="btn btn-secondary btn-lg" to={portalPath}>
                {portalLabel}
              </Link>
            </div>
            <p className="hero-note">
              No smartphone? Call <a href={`tel:${ENV.demoLineDial}`}><strong>{ENV.demoLineDisplay}</strong></a> • In an emergency, call <strong>112</strong> • Seeded NGOs are fictional <code>DEMO DATA</code>.
            </p>
          </div>

          <div className="hero-panel">
            <div className="panel-header">
              <span className="dot dot-red" />
              <span className="dot dot-amber" />
              <span className="dot dot-green" />
              <span className="panel-title">Dispatch Snapshot</span>
            </div>
            <div className="stat-grid">
              <div className="stat-card">
                <div className="stat-value">2 Doors</div>
                <div className="stat-label">Phone call + Flutter map app</div>
              </div>
              <div className="stat-card">
                <div className="stat-value">35 km</div>
                <div className="stat-label">Deterministic geofence check</div>
              </div>
              <div className="stat-card">
                <div className="stat-value">409 Lock</div>
                <div className="stat-label">Atomic DynamoDB NGO claim</div>
              </div>
              <div className="stat-card">
                <div className="stat-value">PII Purge</div>
                <div className="stat-label">Erased after ticket closure</div>
              </div>
            </div>
            <div className="panel-footer">
              <span>AWS API Gateway • Cognito • 17 Lambdas • 7 DynamoDB Tables • Transcribe • Step Functions</span>
            </div>
          </div>
        </div>
      </section>

      <section className="section" id="how-it-works">
        <div className="section-inner">
          <div className="section-head">
            <span className="eyebrow">End-to-End Pipeline</span>
            <h2>From a phone call to verified help on the ground</h2>
            <p className="muted">
              Every request passes through automated transcription, extraction, and deterministic
              safety checks before reaching nearby NGOs.
            </p>
          </div>

          <div className="steps-grid">
            {STEPS.map((s) => (
              <div key={s.num} className="step-card">
                <div className="step-num">{s.num}</div>
                <h3>{s.title}</h3>
                <p>{s.desc}</p>
              </div>
            ))}
          </div>
        </div>
      </section>

      <section className="section section-alt" id="architecture">
        <div className="section-inner">
          <div className="section-head">
            <span className="eyebrow">Design & Guardrails</span>
            <h2>Built for reliability, privacy, and honest oversight</h2>
          </div>
          <div className="pillars-grid">
            {PILLARS.map((p) => (
              <div key={p.title} className="pillar-card">
                <span className="badge">{p.tag}</span>
                <h3>{p.title}</h3>
                <p>{p.desc}</p>
              </div>
            ))}
          </div>
        </div>
      </section>

      <section className="cta-band">
        <div className="cta-inner">
          <div>
            <h2>Ready to test the NGO or Operator workflow?</h2>
            <p>
              Sign in with your demo NGO or Operator credentials to view nearby requests, claim a
              ticket, or review unclear calls.
            </p>
          </div>
          <Link className="btn btn-primary btn-lg" to={portalPath}>
            {portalLabel}
          </Link>
        </div>
      </section>

      <footer className="landing-footer">
        <div className="landing-footer-inner">
          <span>Winter Helpline • Hosted on AWS Amplify</span>
          <span>API Gateway • Cognito • Lambda • DynamoDB • S3 • Transcribe • Location • Step Functions</span>
        </div>
      </footer>
    </div>
  );
}
