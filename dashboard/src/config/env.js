export const ENV = {
  apiBaseUrl: (import.meta.env.VITE_API_BASE_URL || '').replace(/\/+$/, ''),
  awsRegion: import.meta.env.VITE_AWS_REGION || 'ap-south-1',
  cognitoUserPoolId: import.meta.env.VITE_COGNITO_USER_POOL_ID || '',
  cognitoClientId: import.meta.env.VITE_COGNITO_CLIENT_ID || '',
  demoLineDisplay: '0141-4946081',
  demoLineDial: '01414946081',
};
