# 0001. Federated plugin with a Pigeon contract
**Decision.** Four packages (API, interface, Android, iOS) joined by generated Pigeon code.
**Why.** Typed calls on both sides and independent platform code.
**Cost.** Generated files are committed; Pigeon is held at 27.x because newer releases need
Dart 3.12 and the installed SDK is 3.11.5, which was deliberately not upgraded.
