# Messagerie décentralisée E2EE via Matrix (Tuwunel) et rétrocompatibilité

Date : 2026-12-13  
Statut : Planifié (conception validée)

---

## 1. Objectif et principe de rétrocompatibilité

Introduire une messagerie chiffrée de bout en bout (E2EE) et fédérée entre **Militant Flutter** (`militant-flutter`, Android/iOS) et **Militant Web V2** (`militant-web-v2`) via le protocole **Matrix** (`Olm`/`Megolm` via `vodozemac`), tout en conservant **100 % de rétrocompatibilité** avec la messagerie historique de `militant-api-v2`.

- **Anciens clients** : continuent d'utiliser les endpoints historiques (`/v1/messages.php`, `/v2/messages`, `/v1/message_groups.php`, `/v2/message_groups`).
- **Transition dans `militant-flutter`** : les conversations classiques restent accessibles ; un **bandeau de transition** apparaît lorsqu'un correspondant dispose d'un compte Matrix actif pour ouvrir un fil chiffré E2EE dédié.

---

## 2. Intégration dans `militant-flutter`

- **Service dédié** : `MatrixMessagingService` dans `lib/services/` basé sur les packages `matrix` (Dart) et `vodozemac` (FFI natif Android/iOS).
- **Session par appareil** : appel à `POST /v2/messaging/matrix_session` sur `militant-api-v2` pour obtenir un `device_id` et un `access_token` propres au téléphone.
- **Stockage multi-comptes** : base SQLite locale isolée par compte utilisateur dans `account_switcher_service.dart`.
- **Cross-Signing et 4S/SSSS** : déverrouillage des clés via clé de récupération 4S ou vérification interactive (QR/SAS) entre Mobile et Web V2.
- **Périmètre V1** :
  - Texte + images/fichiers chiffrés (Media Repository Matrix).
  - Nouveaux salons de groupe créés côté Matrix (indépendants des anciens `message_groups` MySQL).
  - Notifications push génériques (« Nouveau message chiffré ») via la passerelle push, sans déchiffrement natif en arrière-plan en V1.
