import 'package:flutter/widgets.dart';

/// Feature catalog with an explicit English fallback, as in karaoke_strings.
enum PrivateLabel {
  title("Private connections", "Connexions privées"),
  subtitle("WireGuard, Tailscale or Tailcat", "WireGuard, Tailscale ou Tailcat"),
  scan("Scan a QR code", "Scanner un code QR"),
  camera(
    "Camera unavailable. Allow camera access or open a QR image instead.",
    "Caméra indisponible. Autorisez la caméra ou ouvrez une image du code QR.",
  ),
  error(
    "Could not finish this step. Check the connection and unlock your device’s secure storage, then try again.",
    "Vérifiez la connexion et déverrouillez le stockage sécurisé de votre appareil, puis réessayez.",
  ),
  loaded(
    "File loaded. Check the server address before continuing.",
    "Fichier chargé. Vérifiez l’adresse du serveur avant de continuer.",
  ),
  preparing("Preparing a one-time pairing code…", "Préparation du code de jumelage à usage unique…"),
  instructions(
    "In Pleazyng on your phone, open Private connections and choose Scan a QR code. Keep this code private. It expires in 3 minutes.",
    "Sur votre téléphone, ouvrez Connexions privées dans Pleazyng et choisissez Scanner un code QR. Gardez ce code secret. Il expire dans 3 minutes.",
  ),
  received(
    "Setup received. Check the address and confirm you trust the sender before connecting.",
    "Configuration reçue. Vérifiez l’adresse et l’identité de la personne qui vous l’a envoyée.",
  ),
  cancel("Cancel", "Annuler"),
  sent("Sent. Finish setup on the other device.", "Envoi terminé. Terminez la configuration sur l’autre appareil."),
  approve(
    "Scan to approve this device or open sign-in here.",
    "Scannez le code pour autoriser cet appareil ou connectez-vous ici.",
  ),
  checking("Checking your media server…", "Vérification du serveur multimédia…"),
  saved(
    "Server reached. Use @ when signing in. Pleazyng will reconnect automatically.",
    "Serveur accessible. Utilisez @ pour vous connecter. Pleazyng se reconnectera automatiquement.",
  ),
  login("Open sign-in", "Se connecter"),
  cancelling("Cancelling…", "Annulation…"),
  locked(
    "Unlock secure storage and reopen Pleazyng to restore private connections.",
    "Déverrouillez le stockage sécurisé et relancez Pleazyng pour rétablir les connexions privées.",
  ),
  success("Server reached through @.", "Serveur accessible via @."),
  test("Test", "Tester"),
  forget("Forget", "Oublier"),
  heading("Connect to a private server", "Connexion à un serveur privé"),
  intro(
    "Choose what you have. Your other apps keep their usual connection.",
    "Choisissez une méthode. Vos autres applications gardent leur connexion habituelle.",
  ),
  scanWire("Scan WireGuard QR", "Scanner le code QR WireGuard"),
  choose("Choose file or QR image", "Choisir un fichier ou une image QR"),
  hidden("Connection details hidden", "Détails de connexion masqués"),
  newSetup("Set up another device", "Configurer un autre appareil"),
  pause("Pause", "Suspendre"),
  resume("Resume", "Reprendre"),
  automatic("Automatic", "Automatique"),
  paused("Paused", "En pause"),
  forgetWarning(
    "Future requests may connect directly to this server.",
    "Les prochaines requêtes pourront accéder directement à ce serveur.",
  ),
  scanHint("WireGuard or a Pleazyng pairing code", "WireGuard ou code de jumelage Pleazyng"),
  open("Open a file or QR image", "Ouvrir un fichier ou une image QR"),
  phone("Set up using my phone", "Configurer avec mon téléphone"),
  phoneHint("Receive a WireGuard setup over Tailcat", "Recevoir une configuration WireGuard via Tailcat"),
  clientPairTitle("Pair this TV or console", "Associer ce téléviseur ou cette console"),
  clientPairFound(
    "Device found. Check its short code, then choose the saved connection to use.",
    "Appareil trouvé. Vérifiez son code, puis choisissez la connexion enregistrée à utiliser.",
  ),
  clientPairCancel("Cancel device pairing", "Annuler l’association de l’appareil"),
  clientPairWaiting("Your TV or console is waiting", "Votre téléviseur ou console attend"),
  clientPairCheck(
    "Compare code @ on the TV or console, then choose a saved route. It expires after three minutes.",
    "Comparez le code @ sur le téléviseur ou la console, puis choisissez une connexion enregistrée. Il expire dans trois minutes.",
  ),
  clientPairSaved(
    "Save this connection, then pair code @ from the connection list.",
    "Enregistrez cette connexion, puis associez le code @ depuis la liste des connexions.",
  ),
  clientPairConfirm("Share @ with this device?", "Partager @ avec cet appareil ?"),
  clientPairAction("Pair device", "Associer l’appareil"),
  clientPairCode(
    "Check that the device shows pairing code @ before sharing.",
    "Vérifiez que l’appareil affiche le code d’association @ avant le partage.",
  ),
  clientPairAccess(
    "It will get access to @ through this phone while the private connection is active.",
    "Il aura accès à @ via ce téléphone tant que la connexion privée reste active.",
  ),
  clientPairTrust(
    "Keep Pleazyng running and pair only on a network you trust.",
    "Laissez Pleazyng ouvert et associez uniquement sur un réseau de confiance.",
  ),
  clientPairReady(
    "Device paired. Keep Pleazyng open on this phone while watching.",
    "Appareil associé. Gardez Pleazyng ouvert sur ce téléphone pendant la lecture.",
  ),
  clientPairStop("Stop device sharing", "Arrêter le partage avec l’appareil"),
  clientPairStopped("Device sharing stopped.", "Le partage avec l’appareil est arrêté."),
  another("Send to another device", "Envoyer à un autre appareil"),
  anotherHint("Use a one-time pairing code", "Utiliser un code de jumelage à usage unique"),
  tailnet("Tailscale or Headscale", "Tailscale ou Headscale"),
  tailnetHint("Sign in to your tailnet", "Se connecter au réseau privé"),
  catHint("Use a private listener address", "Utiliser une adresse privée Tailcat"),
  edit("Paste or edit a configuration", "Coller ou modifier une configuration"),
  fresh("Use a fresh file made for the other device.", "Utilisez un nouveau fichier créé pour l’autre appareil."),
  check(
    "Pleazyng checks the server before saving. Use this same address when you sign in.",
    "Pleazyng vérifie le serveur avant d’enregistrer. Utilisez la même adresse pour vous connecter.",
  ),
  address("Server address", "Adresse du serveur"),
  name("Name (optional)", "Nom (facultatif)"),
  home("Home", "Maison"),
  control("Headscale URL (optional)", "URL Headscale (facultative)"),
  config("WireGuard configuration", "Configuration WireGuard"),
  catAddress("Tailcat address", "Adresse Tailcat"),
  hide("Hide details", "Masquer les détails"),
  show("Show and edit details", "Afficher et modifier les détails"),
  sendSetup("Send setup", "Envoyer la configuration"),
  save("Test and save", "Tester et enregistrer"),
  send("Send", "Envoyer"),
  sendQuestion("Send private setup?", "Envoyer la configuration privée ?"),
  sendWarning(
    "Only send a new WireGuard file created for the receiving device. Anyone with the matching receiver can use this key.",
    "Envoyez uniquement un nouveau fichier WireGuard créé pour cet appareil. Le destinataire pourra utiliser cette clé.",
  ),
  replace("Replace", "Remplacer"),
  replaceQuestion("Replace @?", "Remplacer @ ?"),
  replaceDetail("This replaces the private connection for @.", "La connexion privée pour @ sera remplacée."),
  forgetQuestion("Forget @?", "Oublier @ ?"),
  starting("Starting @…", "Démarrage de @…");

  const PrivateLabel(this.en, this.fr);
  final String en, fr;
}

String privateLabel(BuildContext context, PrivateLabel key, [Object? argument]) {
  final language = Localizations.maybeLocaleOf(context)?.languageCode;
  final message = language == 'fr' ? key.fr : key.en;
  return argument == null ? message : message.replaceFirst('@', argument.toString());
}
