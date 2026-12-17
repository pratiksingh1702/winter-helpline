# Manual Steps Required from the Human

Everything that cannot be done via AWS SAM / code is listed here in order.

## Phase 0 (Needed Now)
1. **Install AWS CLI v2 & AWS SAM CLI** (neither `aws` nor `sam` is currently on PATH):
   - AWS CLI v2 (Windows MSI): https://awscli.amazonaws.com/AWSCLIV2.msi
   - AWS SAM CLI (Windows MSI): https://docs.aws.amazon.com/serverless-application-model/latest/developerguide/install-sam-cli.html
   - After installing, open a new terminal and run `aws configure` with an IAM user's Access Key / Secret Key (default region `ap-south-1`, output `json`).
2. **Set an AWS Budget Alert** (before any deploy):
   - Go to **AWS Billing and Cost Management** -> **Budgets** -> **Create budget** -> **Zero spend / Cost budget** (e.g. monthly cap of \$15 or \$25 with email alerts at 50%, 80%, 100%) to protect your \$100 free credit.
3. **Request / Verify Amazon Bedrock Model Access:**
   - Open **AWS Console** -> **Amazon Bedrock** (check `ap-south-1` Mumbai first) -> **Model access** -> Enable/verify access to a fast, low-cost model (e.g. Amazon Nova Lite / Nova Micro or Claude 3.5 Haiku / Claude 3 Haiku, whichever is available and enabled on your account).
4. **Create a GitHub Repository:**
   - Create an empty GitHub repo (e.g. `winter-helpline`) and share the HTTPS or SSH remote URL so we can push after every phase.

## Later Phases
- **Phase 5:** Record at least **3 real phone-quality Hindi audio clips** (different noise conditions) for testing.
- **Phase 6 (6D):** Create a **Firebase project** for FCM push notifications and download the service account / Android `google-services.json` (kept out of git).
- **Phase 6 / 7:** Install **Flutter SDK** (if not already installed elsewhere on the machine) and test **Tasker/MacroDroid + FolderSync** on your Android phone.
