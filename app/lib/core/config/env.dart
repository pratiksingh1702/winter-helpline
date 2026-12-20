/// Runtime configuration via `--dart-define` with dev stack defaults.
class Env {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://8eho8qstr7.execute-api.ap-south-1.amazonaws.com',
  );
  static const cognitoUserPoolId = String.fromEnvironment(
    'COGNITO_USER_POOL_ID',
    defaultValue: 'ap-south-1_t7qByU7h4',
  );
  static const cognitoClientId = String.fromEnvironment(
    'COGNITO_CLIENT_ID',
    defaultValue: '5s20u985p54g7f0iteeka5aud8',
  );
  static const awsRegion = String.fromEnvironment(
    'AWS_REGION',
    defaultValue: 'ap-south-1',
  );
  static const demoLineDisplay = '0141-4946081';
  static const demoLineDial = '01414946081';
}
