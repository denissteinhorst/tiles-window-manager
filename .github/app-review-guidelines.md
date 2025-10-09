# Before You Submit (Pre-Submission Checks)

- Test your app thoroughly: no crashes, no blocking bugs
- Ensure all metadata is complete and accurate
- Provide up-to-date contact information
- Give reviewers full access (demo accounts, credentials, hardware, endpoints)
- Ensure backend services are live and reachable
- In review notes, explain any non-obvious features, flows, or in-app purchases
- Remove placeholder content, stub pages, or skeleton UIs
- Verify compliance with all related guides (Design, APIs, Marketing, etc.)
- Apple Developer

## 1. Safety

### 1.1 Objectionable Content

- No defamatory, harassing, or discriminatory content (religion, race, gender, etc.)
- No graphic violence, torture, or encouragement of violence
- No portrayal or facilitation of illegal weapons, or advice to obtain them
- No pornography or overt sexual content
- No inflammatory religious commentary or mis-quoting religious texts
- No false, deceptive, or prank features (e.g. “fake location tracker”)
- Apple Developer

### 1.2 User-Generated Content (UGC)

If your app allows users to submit content:

- Must filter objectionable content
- Must allow reporting of offensive content
- Must allow blocking of abusive users
- Must publish valid contact information
- Apps dominated by explicit, bullying, or “hot-or-not” content are disallowed
- If external content may include “NSFW,” it must be hidden by default and only shown after user opt-in
- Apple Developer

### 1.3 Kids Category (if targeting children)

- No external links, ads, or distractions without parental gate
- Must comply with global laws on children’s data
- Cannot send identifiable or device info to third parties
- Limit analytics and ad collection to non-identifiable data; no IDFA from kids
- Ads must follow safe practices, be age-appropriate, and human reviewed
- Apple Developer

### 1.4 Physical Harm & Health

- Medical/health apps claiming measurements must validate methodology and disclaim limits
- Drug dosage calculators require verified backing or regulatory approval
- Apps must not encourage use of illegal drugs, excessive alcohol, or tobacco
- Must not promote physically risky behaviors (e.g. “challenges” encouraging harm)
- Apple Developer

### 1.5 Developer Information

- App & support pages must provide reliable contact methods
- Passes (Wallet passes) must include valid contact and correct certificates
- Apple Developer

### 1.6 Data Security

- Collected user data must be stored securely
- Prevent unauthorized access, disclosure, or misuse
- Third-party SDKs or analytics must follow same security rules
- Apple Developer

### 1.7 Reporting Criminal Activity

- Apps for crime reporting must involve local law enforcement
- Only allowed in jurisdictions where law enforcement is active
- Apple Developer

## 2. Performance

### 2.1 App Completeness

- Submit final, fully functional binaries (no placeholders)
- Demo mode or test accounts must show full features
- Crash-prone, broken, or partial apps will be rejected
- In-app purchases must be live, visible, functional, and testable by reviewers
- Apple Developer

### 2.2 Beta / Test Versions

- Betas or trials should be done via TestFlight
- TestFlight builds must comply with guidelines too
- You cannot exchange TestFlight access for payments or incentives
- Apple Developer

### 2.3 Metadata Accuracy

- Descriptions, screenshots, previews must reflect actual app behavior
- Do not hide features or include “undisclosed / dormant” functionality
- Marketing must not misrepresent capabilities
- Screenshots should show actual in-app usage, not splash or empty pages
- Previews must use video of the app, not external animation gimmicks
- Metadata must be aligned across languages, properly localized
- Use correct age rating; no misleading or disallowed words in metadata
- New features must be described in “What’s New” notes
- In-app events metadata must match actual events and be accurate
- Apple Developer

### 2.4 Hardware & System Compatibility

- iPhone apps should support iPad when feasible
- App should not drain battery, overheat device, or abuse hardware
- No hidden background tasks unrelated to core functions
- ~~macOS apps must be sandboxed, use proper APIs, avoid installers or root access~~ (we're an exception)
- Apps must run on the current OS, avoid deprecated or optional technologies
- No modifying system settings or requiring restarts for normal use
- No auto-launch, no continuous background processes after quit, no hidden code execution
- Apple Developer

### 2.5 Software & APIs

- Only use public APIs; avoid private or undocumented APIs
- Apps must be self-contained; cannot download code to alter functionality later
- Educational apps that permit code execution must expose source to users
- No distributing viruses, malicious code, or code that disrupts system
- Background tasks only for allowed purposes (e.g. VoIP, audio, location)
- Must function on IPv6-only networks
- Web content must use WebKit unless you have entitlement
- Do not disable system UI features or native behavior
- No empty ad banners or test ads at launch
- Siri / Shortcuts / Intent integration must be limited to intents you fully support
- CallKit / SMS spam extensions: block only confirmed spam and explain criteria
- Face recognition for authentication must rely on LocalAuthentication and fallback for minors
- All recording, logging, camera, mic use must obtain consent and show visible/audible indicators
- Apps offering file pickers must expose iCloud Files / Files app
- Widgets, extensions must relate to app content; no ads in extensions
- App Clips must not contain ads and must integrate function into main app
- Ads should only appear in main app binary (not in extensions, widgets, keyboards)
- Targeting based on sensitive data (health, classroom, kids) is disallowed unless explicit consent
- Ads must show clearly, allow easy dismissal, disclose targeting parameters and opt-out
- Apple Developer

## 3. Business / Monetization

### 3.1 Payments / In-App Purchase (IAP)

- Unlocking features must use IAP; no license keys, external codes, crypto unlocks
- In-app currencies or “tips” must be via IAP
- Purchased items and currencies cannot expire; include restore mechanism
- Giftable IAP items must follow rules (only refunded to original purchaser)
- For Mac apps, plug-ins may use alternative unlocking if allowed
- Loot boxes or random item mechanics: disclose odds before purchase
- Digital gift cards (redeemable for digital goods) must be sold via IAP
- Free trial offers must disclose duration, end state, and downstream charges
- In non-US stores, no external links/calls to purchase mechanisms beyond IAP
- In US only, with proper entitlements, you may include a link to purchase outside the app
- Subscriptions must give continuing value, last at least 7 days, and work across user’s devices
- Users must be able to upgrade/downgrade cleanly
- Changes to models must not remove functionality for existing users
- Advertising or promotional apps must use IAP for digital content
- For goods or services consumed outside the app, use traditional payments (e.g. Apple Pay)
- Non-IAP payments allowed for goods or services outside the app (e.g. physical goods)
- Reader apps (e.g. books, audio, video) may allow external account access under rules
- Apps that offer NFT-based features may display NFTs but not use external purchase mechanisms
- Hardware-required features can unlock without IAP only in limited cases and must still offer IAP path
- Apple Developer

### 3.2 Other Business Considerations

- You may promote your own apps inside the app, if it’s not just a catalog
- Avoid designing your app mainly for ads or as an ad funnel
- Disallowed: manipulating charts, reviews, or incentivizing user ratings
- Fundraising or donation collection: must follow special rules (often free apps and outside-app payments)
- Financial service apps must be from legitimate institutions with correct licenses
- Apps for personal loans must fully disclose APR, terms, and abide by limits
- Review or manipulate visibility rankings only through permitted methods
- Apple Developer

## 4. Design & UX

### 4.1 No Copycats / Impersonation

- Do not clone other apps, UI, or themes
- Do not impersonate other services, or mislead users
- Violations may result in removal from Developer Program
- Apple Developer

### 4.2 Minimum Functionality

- App must offer unique, useful, or engaging functionality—not just a wrapper or web view
- Catalogs, content aggregators, link collections with minimal UI are rejected
- If additional downloads are needed at launch, disclose size and ask consent
- Apps based on templates: must add meaningful custom behavior
- Remote desktop or streaming client apps: must be properly constrained per guidelines
- Apple Developer

### 4.3 Spam / App Store Fraud

- Don’t create many versions of the same app under different bundle IDs
- Avoid flooding categories with minimal-difference apps
- Do not try to manipulate visibility via fake reviews or other tricks
- Apple Developer

### 4.4 Extensions (e.g. keyboards, Safari, etc.)

- Must follow extension guidelines, include UI and settings
- Extensions must declare their function in metadata
- Extensions cannot contain ads or IAPs
- Keyboard extensions: must provide typing, not launch external apps or hijack UI
- Safari extensions: must run in modern Safari, not interfere with UI, no malicious behavior
- Apple Developer

### 4.5 Apple Services & APIs

- You may use approved RSS feeds, but you may not scrape Apple sites
- Music, Apple Music integration: must follow branding and licensing rules
- Access to Apple Music user data must be disclosed and not used for ads or profiling
- Do not spam via Apple services (GameCenter, Push, etc.)
- Push notifications cannot be mandatory and must not share sensitive personal data
- Game Center IDs should be used only per terms and not exposed externally
- Only use Apple emoji in allowed contexts
- No references to non-Apple platforms unless justified
- Apple Pay: full, correct disclosure of terms, renewal, cancellation, charges
- Do not monetize built-in OS features (camera, push, iCloud APIs, etc.)
- Apple Developer

### 4.6 Mini Apps, Chatbots, Emulators, Plugins

- If your app embeds mini-apps or plugin environments, you remain responsible for their behavior
- They must obey all privacy, content, and payment rules
- Cannot expose native APIs unless approved
- You must index and provide metadata for embedded software
- App must use the age rating of the most restrictive content included
- Apple Developer

### 4.7 Login / Authentication

- If offering social / third-party login (Facebook, Google, etc.), also offer an alternative login method
- Third-party login must limit data collected (name, email) and allow privacy (e.g. hide email)
- No tracking via social login data without explicit consent
- Apple Developer

### 4.8 Apple Pay & Transactions

- All purchase terms (renewal, charges, cancellation) must be clear before payment
- Use correct Apple Pay UI & branding
- Recurring payments via Apple Pay must disclose term, cancellation, billing, etc.
- Apple Developer

### 4.9 Monetization of Built-in Features

- You cannot charge for or gate OS-native capabilities (e.g. camera, gyroscope, screen time)
- No monetization of Apple services (iCloud, Apple Music access) unless allowed under licensing
- Apple Developer

## 5. Legal, Privacy & Intellectual Property

### 5.0 Legal Compliance

- The app must obey local laws in all regions it is distributed
- Apps promoting criminal or reckless acts will be rejected
- Severe violations (trafficking, child exploitation) may trigger authority notifications
- Apple Developer

### 5.1 Privacy & Data Handling

#### 5.1.1 Data Collection & Storage

- Privacy policy must be linked in metadata and inside the app
- Must clearly state what data is collected, how, usage, retention, sharing
- Any third parties receiving user data must match or exceed your privacy protections
- Must explain how users can revoke consent or delete data
- Apps must request user permission for data collection, even if “anonymous”
- Users must be able to revoke social login tokens from the app
- Do not store social network credentials off device
- SafariViewController cannot be hidden or used to track users secretly
- Collecting personal data from sources other than direct user input requires explicit consent

#### 5.1.2 Data Use & Sharing

- Cannot share personal data without explicit permission
- Use of data must align with the stated purpose
- Must use App Tracking Transparency for tracking across apps
- Users must not be forced to enable system features (tracking, location, push) to use core app features
- Data repurposing requires additional consent
- Cannot reconstruct user profiles from anonymized data
- Do not use Contact, Photos, or list of installed apps for building external databases
- Sensitive categories (health, children) require extra care and restrictions

#### 5.1.3 Health / Research

- Health or medical data must not be used for ads or profiling
- Cannot write false health data; must not store health data in iCloud
- Research with human subjects (especially minors) must use informed consent and ethics review
- Must provide contact, process, and withdrawal in consent disclosures

#### 5.1.4 Kids & Privacy

- Must follow COPPA / GDPR or regional laws regarding children’s data
- Parental consent and stricter limitations apply

- Apple Developer

### 5.2 Intellectual Property & Content Rights

- Only use content (images, music, trademarks) you own or have licensed
- Do not infringe copyrights, patents, or trademarks
- Apps must be submitted by the legal owner or licensee of required IP
- If using third-party sites or APIs, ensure permission for use and monetization
- Apps must not enable illicit media downloading (e.g. YouTube ripping)
- Must not falsely imply Apple endorsement or confuse users with Apple branding
- Do not replicate Apple products or UI too closely
- No use of Apple emoji outside approved contexts
- For Apple Music or iTunes content, display the proper links and attribution
- Apple Developer

### 5.3 Games, Gambling & Lotteries

- Must follow applicable regulation for gambling or financial games
- Many types of betting or speculative services are disallowed unless properly licensed
- Apple Developer

### 5.5 Mobile Device Management (MDM)

- MDM apps require explicit entitlement and must be from approved entities
- MDM apps must declare data use clearly in interface
- Prohibited from selling or disclosing user device/app data to third parties
- Configuration profiles must conform to privacy and usage rules
- Apple Developer

### 5.6 Developer Code of Conduct & Trust

- Treat users and Apple respectfully (no harassment, intimidation, misleading acts)
- Don't manipulate App Store metrics, reviews, or rankings
- Represent yourself truthfully
- Repeated misconduct will result in account termination
- Responses to App Store reviews must remain on point—not marketing or spam
- Use the official API to prompt ratings, not custom review funnels
- Maintain account identity and business transparency
- Apple Developer

## After Submission & Review Process

- Apple will review your app; complex or suspicious apps may incur longer review
- You may request expedited review for critical issues (abuse sparingly)
- Release dates may delay appearance even after approval
- If rejected, you can appeal and resubmit with clarifications
- Bug-fix submissions may bypass certain rejections (unless legal/safety issues)
- Always maintain consistency in subsequent updates with what was approved
