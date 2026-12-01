# Checkdin Partner (Flutter)

Hotel app with the same design system as the customer app.

## In this version
Home, bookings, check-in, extension requests, rooms (14 days), pricing, earnings and payout request, notifications,
password / activation, support, offline screen, hotel details, photos and amenities, reviews, guest messages
(via WhatsApp / SMS / call), reports, team, activity log.
"Try sample data" opens the app without a login (check-in code: 123456).

## Build the APK
Push to `flutter`, then open **Actions → Build partner APK** and download the artifact.
Uses the application id `com.checkdin.partner`: uninstall the older partner app first.

## Not yet
Alerts while the app is closed, in-app chat, property switching, raising tickets in the app, release signing.
Earnings commission is fixed at 0% in `lib/screens/earnings.dart`.
