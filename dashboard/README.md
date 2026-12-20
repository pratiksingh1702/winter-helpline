# Winter Helpline — NGO & Operator Web Dashboard

React 18 + Vite web portal for verified NGOs and helpline operators, built directly on the existing AWS HTTP API (`docs/openapi.yaml`).

## Setup & Run Locally

1. Copy `.env.example` to `.env` and fill in your deployed stack values:
   ```bash
   cp .env.example .env
   ```
   Required `VITE_` variables:
   - `VITE_API_BASE_URL`
   - `VITE_AWS_REGION`
   - `VITE_COGNITO_USER_POOL_ID`
   - `VITE_COGNITO_CLIENT_ID`

2. Install dependencies and start the dev server:
   ```bash
   npm install
   npm run dev
   ```
   Open `http://localhost:5173`.

3. Build for production:
   ```bash
   npm run build
   ```
   Output is generated in `dashboard/dist/`.

## Hosting Proposal (Not Deployed Yet)

The smallest ways to host `dashboard/dist/` on AWS are:

1. **AWS Amplify Hosting (Recommended — simplest):**
   - Connect the GitHub repo (`dashboard/` as app root, build command `npm run build`, output `dist`), and add SPA rewrite (`</^[^.]+$|\.(?!(css|gif|ico|jpg|js|png|txt|svg|woff|woff2|ttf|map|json)$)([^.]+$)/> -> /index.html` `200`).
   - Gives an `https://<branch>.<id>.amplifyapp.com` URL automatically.
2. **Amazon S3 + CloudFront:**
   - Static website bucket (private with OAC) behind CloudFront with custom error response `403/404 -> /index.html` (`200`) for React Router.

**Before deploying either option:** Add the resulting `https://...` hosting origin to `WinterHttpApi.CorsConfiguration.AllowOrigins` in `backend/template.yaml` (or keep `*` for dev) and re-deploy SAM.
