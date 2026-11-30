# Authentication Setup

Guide for implementing Apple Sign In, Google OAuth, and email/password authentication with Supabase in iOS apps.

## Apple Sign In

### Prerequisites

- Active Apple Developer Account
- App ID with Sign in with Apple capability
- Supabase project

### Setup Steps

**1. Enable in Apple Developer Portal**

- Go to [Certificates, Identifiers & Profiles](https://developer.apple.com/account)
- Select your App ID (e.g., `com.yourcompany.yourapp`)
- Enable **Sign in with Apple**
- Save changes

**2. Configure Xcode**

- Open your project
- Target → **Signing & Capabilities** → **+ Capability**
- Add **Sign in with Apple**
- Verify `.entitlements` includes `com.apple.developer.applesignin`

**3. Supabase Configuration**

For iOS-only apps, no Supabase setup needed—native authentication uses `signInWithIdToken` directly.

For web or cross-platform, configure Apple OAuth:

**Create Service ID** (Apple Developer Portal):

- Identifiers → **+** → **Services IDs**
- Description: `Your App Web Auth`
- Identifier: `com.yourcompany.yourapp.web`
- Enable **Sign in with Apple** → Configure
- Primary App ID: Select your app ID
- Website URL: `your-project-ref.supabase.co`
- Return URLs: `https://your-project-ref.supabase.co/auth/v1/callback`
- Save and register

**Configure Supabase**:

- [Supabase Dashboard](https://supabase.com/dashboard) → Authentication → Apple
- Enable provider
- Client IDs: `com.yourcompany.yourapp.web`

**Generate Secret Key** (JWT):

Create key in Apple Developer Portal:

- Keys → **+** → Name: `Your App Apple Sign In Key`
- Enable **Sign in with Apple** → Configure → Select your app ID
- Download `.p8` file (once only!)
- Note **Key ID** and **Team ID**

Generate JWT:

```bash
brew install mike-engel/jwt-cli/jwt-cli
jwt encode --alg ES256 --kid "YOUR_KEY_ID" --iss "YOUR_TEAM_ID" --exp "+180d" \
  --aud "https://appleid.apple.com" --sub "com.yourcompany.yourapp.web" \
  --secret @path/to/AuthKey_KEYID.p8
```

Paste JWT in Supabase **Secret Key** field. ⚠️ Expires every 6 months.

## Google OAuth

### Setup Steps

**1. Create OAuth Client** ([Google Cloud Console](https://console.cloud.google.com))

- APIs & Services → Credentials → **+ CREATE CREDENTIALS** → OAuth client ID
- Type: **Web application** (required for Supabase)
- Name: `Your App Web OAuth`
- Authorized redirect URIs: `https://your-project-ref.supabase.co/auth/v1/callback`
- Save and note **Client ID** and **Client Secret**

**2. Configure OAuth Consent Screen**

- APIs & Services → OAuth consent screen
- Type: **External** (or Internal for G Suite)
- App name, support email, developer contact
- Scopes: `email`, `profile`, `openid`

**3. Configure Supabase**

- Authentication → Providers → Google
- Enable provider
- Enter **Client ID** and **Client Secret**
- Save

**4. Add App Redirect URL**

- Authentication → URL Configuration → Redirect URLs
- Add: `yourapp://auth/callback` (replace `yourapp` with your URL scheme)

**5. Configure iOS App**

Add URL scheme to `Info.plist`:

```xml
<key>CFBundleURLTypes</key>
<array>
    <dict>
        <key>CFBundleTypeRole</key>
        <string>Editor</string>
        <key>CFBundleURLSchemes</key>
        <array>
            <string>yourapp</string>
        </array>
    </dict>
</array>
```

The BetterFit app uses `betterfit://auth/callback`. The root scene forwards
incoming OAuth URLs to the package auth service.

## Email & Password

Enabled by default in Supabase. Optionally configure email verification:

- Dashboard → Authentication → Email Templates
- Customize confirmation email
- Require verification before access

## Local Development

```bash
supabase start
supabase status  # Get API URL and anon key
```

Configure app with local credentials:

```swift
let supabaseURL = URL(string: "http://127.0.0.1:54321")!
let supabaseKey = "your-anon-key"
```

**Services:**

- Studio: http://127.0.0.1:54323
- API: http://127.0.0.1:54321
- Email: http://127.0.0.1:54324

**Testing:**

- ✅ Email/password works immediately
- ✅ Apple Sign In (requires Apple Developer setup)
- ⚠️ Google OAuth (requires Cloud Console setup)

Test URL scheme:

```bash
xcrun simctl openurl booted "yourapp://auth/callback?test=1"
```

## Authentication in BetterFit

The iOS app uses the Swift package's `AuthService` for Apple and Google sign-in,
email and password sign-in, session restoration, and sign-out. The service
exposes the account ID and optional email through `AuthenticatedUser`.

The app supplies its OAuth redirect URL and observes session changes.
`AuthService.makePersistenceService()` gives cloud persistence access to the
same authenticated session.

## Troubleshooting

**Redirect URI mismatch:**

- Verify `yourapp://auth/callback` in Supabase URL Configuration
- Verify Supabase callback in Google Cloud authorized URIs

**OAuth doesn't redirect back:**

- Check `CFBundleURLSchemes` includes your URL scheme
- Verify the root scene receives the callback in `.onOpenURL`.
- Test URL delivery with `xcrun simctl openurl booted betterfit://auth/callback?test=1`.

**Invalid client error:**

- Confirm Client ID/Secret match in Supabase and Cloud Console
- Google OAuth requires **Web application** client type, not iOS
- Check OAuth consent screen is published

**Apple Sign In fails:**

- Verify Sign in with Apple capability enabled in Xcode
- Bundle ID must match Apple Developer Portal
- For native iOS, no Supabase Apple provider setup needed
