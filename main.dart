// FixMester - main.dart (javított változat)
//
// Felépítés:
//   1. Konstansok
//   2. Modellek
//   3. Adatréteg (ExpertRepository)  <-- ide csatlakozik majd a szerver
//   4. Segédek (képek, hívás, dialógusok)
//   5. Képernyők és ablakok
//
// ADATRÉTEG:
//   Az app a FirebaseExpertRepository-t használja (bejelentkezés, adatbázis,
//   képtár), ha a kAndroidFirebaseOptions / kIosFirebaseOptions ki van töltve az
//   adott telefontípusra. Különben a LocalExpertRepository fut (demó adatok a
//   memóriában). A Firebase biztonsági szabályai a firestore.rules és a
//   storage.rules fájlokban vannak, ezeket a Firebase konzolba kell másolni.
//
// Szükséges csomagok (pubspec.yaml): url_launcher, image_picker, firebase_core,
// firebase_auth, cloud_firestore, firebase_storage, shared_preferences

import 'dart:async';
import 'dart:io' show File;
import 'dart:math' show Random;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        ValueListenable,
        defaultTargetPlatform,
        kDebugMode,
        kIsWeb;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as material show Text;
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, SystemUiOverlayStyle;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadSavedLanguage();
  try {
    runApp(FixMesterApp(repository: await createRepository()));
  } catch (e) {
    if (kDebugMode) debugPrint('Indítási hiba: $e');
    runApp(const StartupErrorApp());
  }
}

/// Firebase-t használ, ha az adott telefontípusra ki van töltve a beállítás,
/// különben a helyi demó adatokat.
Future<ExpertRepository> createRepository() async {
  final options = currentFirebaseOptions;
  if (options == null) return LocalExpertRepository();
  await Firebase.initializeApp(options: options);
  return FirebaseExpertRepository();
}

class StartupErrorApp extends StatelessWidget {
  const StartupErrorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Az app nem tudott elindulni. Ellenőrizd az '
              'internetkapcsolatot, és indítsd újra!',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 1. KONSTANSOK
// ---------------------------------------------------------------------------

const String kAllProfessions = 'Összes szakma';
const String kAllDistricts = 'Minden kerület';

const List<String> kProfessions = [
  'Vízszerelő',
  'Villanyszerelő',
  'Klímaszerelő',
  'Fűtésszerelő',
  'Festő',
  'Burkoló',
  'Asztalos',
  'Duguláselhárító',
  'Redőnyös',
  'Zár-, és biztonságtechnika',
  'Kertész / Fakivágás',
  'Kárpitos',
  'Kőműves',
  'Takarító',
];

const List<String> kDistricts = [
  'I. kerület',
  'II. kerület',
  'III. kerület',
  'IV. kerület',
  'V. kerület',
  'VI. kerület',
  'VII. kerület',
  'VIII. kerület',
  'IX. kerület',
  'X. kerület',
  'XI. kerület',
  'XII. kerület',
  'XIII. kerület',
  'XIV. kerület',
  'XV. kerület',
  'XVI. kerület',
  'XVII. kerület',
  'XVIII. kerület',
  'XIX. kerület',
  'XX. kerület',
  'XXI. kerület',
  'XXII. kerület',
  'XXIII. kerület',
];

const int kMaxWorkPhotos = 8;

/// Ingyenes próbaidő (napokban) a regisztrációtól számítva, és a havi díj.
/// Amíg kEnforcePayment hamis, minden profil látható marad a próbaidő után is.
/// Igazra csak akkor állítsd, ha a fizetés már működik, és az ÁSZF "Díjak"
/// része is frissítve van.
const int kTrialDays = 30;
const int kMonthlyFeeHuf = 3000;
const bool kEnforcePayment = false;

/// Csak fejlesztéshez: true-ra állítva DEBUG módban megjelenik az admin felület.
/// Éles (release) buildben sosem aktív. Valódi adminhoz szerveres bejelentkezés kell.
const bool kDevAdmin = false;

/// SZOLGÁLTATÓI ADATOK AZ ÁSZF-HEZ ÉS AZ ADATVÉDELMI TÁJÉKOZTATÓHOZ.
/// Éles kiadás előtt írd át a szögletes zárójeles részeket a saját adataidra!
/// (Debug módban az app figyelmeztet, amíg valahol még szögletes zárójel van.)
const String kProviderName = '[SZOLGÁLTATÓ NEVE]';
const String kProviderSeat = '[SZÉKHELY / LEVELEZÉSI CÍM]';
const String kProviderRegNo = '[CÉGJEGYZÉKSZÁM / NYILVÁNTARTÁSI SZÁM]';
const String kProviderTaxNo = '[ADÓSZÁM]';
const String kContactEmail = '[KAPCSOLATI E-MAIL CÍM]';

/// Az ÁSZF és az adatvédelmi tájékoztató verziója (dátum). Ha módosítod a
/// szövegeket, írd át; szerverrel ezt kell elmenteni a regisztrációkor.
const String kLegalVersion = '2026-12-20';

bool get legalPlaceholdersLeft => [
  kProviderName,
  kProviderSeat,
  kProviderRegNo,
  kProviderTaxNo,
  kContactEmail,
  kProcessors,
].any((s) => s.startsWith('['));

/// FIREBASE BEÁLLÍTÁSOK
/// Az Android értékek a google-services.json fájlból valók. Ezek nem jelszavak,
/// minden kész appban benne vannak. A valódi védelmet a Firebase biztonsági
/// szabályai adják (firestore.rules, storage.rules).
const FirebaseOptions kAndroidFirebaseOptions = FirebaseOptions(
  apiKey: 'AIzaSyAw2NbL0whd8Oyw10EUeTWp_5txvH1WhVQ',
  appId: '1:13786235062:android:b4f9aff611da89dd4be617',
  messagingSenderId: '13786235062',
  projectId: 'fixmester-d5007',
  storageBucket: 'fixmester-d5007.firebasestorage.app',
);

/// iPhone: töltsd ki a GoogleService-Info.plist alapján (apiKey = API_KEY,
/// appId = GOOGLE_APP_ID, messagingSenderId = GCM_SENDER_ID, projectId =
/// PROJECT_ID, storageBucket = STORAGE_BUCKET, iosBundleId = BUNDLE_ID).
/// Amíg null, iPhone-on a demó adatok futnak.
const FirebaseOptions? kIosFirebaseOptions = null;

FirebaseOptions? get currentFirebaseOptions {
  if (kIsWeb) return null;
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return kAndroidFirebaseOptions;
    case TargetPlatform.iOS:
      return kIosFirebaseOptions;
    default:
      return null;
  }
}

// ---------------------------------------------------------------------------
// NYELVEK (magyar, angol, német) ÉS SZÍNEK
// ---------------------------------------------------------------------------
//
// A szövegek magyarul vannak a kódban. A kTranslations tábla minden magyar
// szöveghez megadja az angol és a német változatot. Lent a Text widget magától
// lefordítja a saját szövegét, ezért a legtöbb helyen nem kell semmit átírni.
// Ahol nem Text widget kapja a szöveget (címke, súgószöveg, hibaüzenet), ott
// a tr() hívás fordít, a beszúrt értékeket tartalmazó mondatoknál a trp().
// Új szöveg: írd be magyarul a kódba, és vedd fel a kTranslations táblába is.
// Új nyelv: vedd fel a kLanguages listába, és minden sorhoz adj hozzá egy elemet.

const Color kInk = Color(0xFF2A1800);
const Color kMuted = Color(0xFF5C564D);
const Color kGreen = Color(0xFF1B7A43);
const Color kOrangeDeep = Color(0xFF9A4B00);
const Color kOrangeSoft = Color(0xFFFFE0B2);
const Color kBorder = Color(0xFFE4E1E8);
const Color kFieldBorder = Color(0xFFCFCAD3);
const Color kPageBg = Color(0xFFF5F5F8);

class AppLanguage {
  final String code;
  final String name;
  const AppLanguage(this.code, this.name);
}

const List<AppLanguage> kLanguages = [
  AppLanguage('hu', 'Magyar'),
  AppLanguage('en', 'English'),
  AppLanguage('de', 'Deutsch'),
];

/// A mostani nyelv kódja. A Text widgetek ezt figyelik, és maguktól frissülnek.
final ValueNotifier<String> appLang = ValueNotifier<String>('hu');

const String _kLangPrefKey = 'app_language';

/// Indításkor: a korábban választott nyelv, különben a telefon nyelve (ha
/// ismerjük), különben magyar.
Future<void> loadSavedLanguage() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_kLangPrefKey);
    if (saved != null && kLanguages.any((l) => l.code == saved)) {
      appLang.value = saved;
      return;
    }
  } catch (_) {
    // Ha a mentett érték nem olvasható, megy tovább a telefon nyelvével.
  }
  final device = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
  if (kLanguages.any((l) => l.code == device)) appLang.value = device;
}

/// Nyelvváltás: azonnal érvényes, és megjegyzi a telefon.
Future<void> setLanguage(String code) async {
  appLang.value = code;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLangPrefKey, code);
  } catch (_) {
    // A mentés nem létfontosságú.
  }
}

final RegExp _districtPattern = RegExp(r'^([IVXL]+)\. kerület$');

/// Lefordítja a magyar szöveget a mostani nyelvre. Ha nincs fordítás
/// (például egy szakember neve), változatlanul visszaadja.
String tr(String hu) {
  final lang = appLang.value;
  if (lang == 'hu') return hu;
  final index = lang == 'de' ? 1 : 0;
  final hit = kTranslations[hu];
  if (hit != null) return hit[index];
  if (hu.endsWith(' kerület')) {
    final match = _districtPattern.firstMatch(hu);
    if (match != null) {
      return index == 1
          ? 'Bezirk ${match.group(1)}'
          : 'District ${match.group(1)}';
    }
  }
  return hu;
}

/// Mint a tr(), de a {név} jelölők helyére beírja az értékeket.
String trp(String hu, Map<String, Object> args) {
  var s = tr(hu);
  args.forEach((key, value) {
    s = s.replaceAll('{$key}', '$value');
  });
  return s;
}

String proCountText(int n) {
  switch (appLang.value) {
    case 'en':
      return n == 1 ? '1 professional' : '$n professionals';
    case 'de':
      return n == 1 ? '1 Fachkraft' : '$n Fachkräfte';
    default:
      return '$n szakember';
  }
}

String districtsCountText(int n) {
  switch (appLang.value) {
    case 'en':
      return n == 1 ? 'Works in 1 district' : 'Works in $n districts';
    case 'de':
      return n == 1 ? 'Tätig in 1 Bezirk' : 'Tätig in $n Bezirken';
    default:
      return '$n kerületben vállal munkát';
  }
}

String reviewCountText(int n) {
  switch (appLang.value) {
    case 'en':
      return n == 1 ? '(1 review)' : '($n reviews)';
    case 'de':
      return n == 1 ? '(1 Bewertung)' : '($n Bewertungen)';
    default:
      return '($n értékelés)';
  }
}

/// A Flutter saját Text widgetjének helyettesítője: ugyanúgy használható, de a
/// szövegét a tr() lefordítja, és nyelvváltáskor magától frissül.
class Text extends StatelessWidget {
  const Text(
    this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  });

  final String data;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final Locale? locale;
  final bool? softWrap;
  final TextOverflow? overflow;
  final TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final TextWidthBasis? textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;
  final Color? selectionColor;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appLang,
      builder: (context, lang, child) => material.Text(
        tr(data),
        style: style,
        strutStyle: strutStyle,
        textAlign: textAlign,
        textDirection: textDirection,
        locale: locale,
        softWrap: softWrap,
        overflow: overflow,
        textScaler: textScaler,
        maxLines: maxLines,
        semanticsLabel: semanticsLabel,
        textWidthBasis: textWidthBasis,
        textHeightBehavior: textHeightBehavior,
        selectionColor: selectionColor,
      ),
    );
  }
}

/// Magyar szöveg -> [angol, német]. Új szöveghez ide is vegyél fel egy sort.
const Map<String, List<String>> kTranslations = {
  'Törlés': ['Delete', 'Löschen'],
  'Mégse': ['Cancel', 'Abbrechen'],
  'Rendben': ['OK', 'OK'],
  'Bezárás': ['Close', 'Schließen'],
  'Küldés': ['Send', 'Senden'],
  'Kimásolva': ['Copied', 'Kopiert'],
  'Másolás': ['Copy', 'Kopieren'],
  'Újrapróbálás': ['Try again', 'Erneut versuchen'],
  'Nem sikerült tárcsázni': [
    'Could not start the call',
    'Anruf konnte nicht gestartet werden',
  ],
  'Hívd a számot kézzel:': [
    'Please dial the number manually:',
    'Bitte wähle die Nummer manuell:',
  ],
  'Megbízható szakemberek a te kerületedben': [
    'Trusted tradespeople in your district',
    'Zuverlässige Handwerker in deinem Bezirk',
  ],
  'Találj megbízható szakembert a kerületedben.': [
    'Find a trusted tradesperson in your district.',
    'Finde einen zuverlässigen Handwerker in deinem Bezirk.',
  ],
  'Nyelv módosítása': ['Change language', 'Sprache ändern'],
  'Keresés név vagy szakma szerint': [
    'Search by name or trade',
    'Suche nach Name oder Beruf',
  ],
  'Szakma': ['Trade', 'Beruf'],
  'Kerület': ['District', 'Bezirk'],
  'Összes szakma': ['All trades', 'Alle Berufe'],
  'Minden kerület': ['All districts', 'Alle Bezirke'],
  'Elérhető szakemberek': ['Available professionals', 'Verfügbare Fachleute'],
  'A szakemberek betöltése nem sikerült. Próbáld újra!': [
    'Could not load the professionals. Please try again!',
    'Die Fachleute konnten nicht geladen werden. Bitte versuche es erneut!',
  ],
  'Nincs a keresésnek megfelelő szakember.': [
    'No professionals match your search.',
    'Keine passenden Fachleute gefunden.',
  ],
  'Hívás': ['Call', 'Anrufen'],
  'Profil': ['Profile', 'Profil'],
  'A te profilod': ['Your profile', 'Dein Profil'],
  'Új': ['New', 'Neu'],
  'Béta verzió': ['Beta version', 'Beta-Version'],
  'A profilod még nem töltődött be. Próbáld újra!': [
    'Your profile has not loaded yet. Please try again!',
    'Dein Profil wurde noch nicht geladen. Bitte versuche es erneut!',
  ],
  'Szakemberek': ['Professionals', 'Fachleute'],
  'Belépés': ['Log in', 'Anmelden'],
  'Regisztráció': ['Sign up', 'Registrieren'],
  'Profilom': ['My profile', 'Mein Profil'],
  'Kilépés': ['Log out', 'Abmelden'],
  'Több': ['More', 'Mehr'],
  'Sikeres belépés!': ['Logged in successfully!', 'Erfolgreich angemeldet!'],
  'Kijelentkeztél.': ['You have logged out.', 'Du hast dich abgemeldet.'],
  'Szakember sikeresen törölve!': [
    'Professional deleted successfully!',
    'Fachkraft erfolgreich gelöscht!',
  ],
  'Aktív előfizetés': ['Active subscription', 'Aktives Abonnement'],
  'Érvényes eddig: {date}': ['Valid until {date}', 'Gültig bis {date}'],
  'Ingyenes próbaidőszak: még {days} nap': [
    'Free trial: {days} days left',
    'Kostenlose Testphase: noch {days} Tage',
  ],
  'Lejár: {date}': ['Ends: {date}', 'Endet: {date}'],
  'Utána havi {fee} Ft a díj.': [
    'After that, the fee is {fee} HUF per month.',
    'Danach beträgt die Gebühr {fee} Ft pro Monat.',
  ],
  'Lejárt próbaidő': ['Trial expired', 'Testphase abgelaufen'],
  'A profilod most nem látszik a listában. A havi díj {fee} Ft.': [
    'Your profile is currently hidden from the list. The monthly fee is {fee} HUF.',
    'Dein Profil ist derzeit nicht in der Liste sichtbar. Die monatliche Gebühr beträgt {fee} Ft.',
  ],
  'Sikeres regisztráció!': [
    'Registration successful!',
    'Registrierung erfolgreich!',
  ],
  'A profilod elmentve, és be vagy jelentkezve.': [
    'Your profile has been saved and you are logged in.',
    'Dein Profil wurde gespeichert und du bist angemeldet.',
  ],
  'Küldtünk egy megerősítő e-mailt a megadott címre. Kattints a levélben lévő linkre (nézd meg a spam mappát is).':
      [
        'We sent a confirmation email to the address you gave. Click the link in the email (check your spam folder too).',
        'Wir haben eine Bestätigungs-E-Mail an die angegebene Adresse gesendet. Klicke auf den Link in der E-Mail (schau auch im Spam-Ordner nach).',
      ],
  'Az első {days} nap ingyenes.': [
    'The first {days} days are free.',
    'Die ersten {days} Tage sind kostenlos.',
  ],
  'Legközelebb az alsó menü Belépés gombjával tudsz belépni az e-mail címeddel és a jelszavaddal. A profilodat belépve, a jelszavad megadásával törölheted.':
      [
        'Next time, log in with the Log in button in the bottom menu, using your email address and password. When logged in, you can delete your profile by entering your password.',
        'Beim nächsten Mal meldest du dich mit der Schaltfläche Anmelden im unteren Menü mit deiner E-Mail-Adresse und deinem Passwort an. Angemeldet kannst du dein Profil löschen, indem du dein Passwort eingibst.',
      ],
  'A profilod elmentve.\n\nA SAJÁT TÖRLÉSI KÓDOD:': [
    'Your profile has been saved.\n\nYOUR OWN DELETION CODE:',
    'Dein Profil wurde gespeichert.\n\nDEIN EIGENER LÖSCHCODE:',
  ],
  'Őrizd meg, mert később csak ezzel tudod törölni a profilodat. Ezt a kódot később nem tudjuk újra megmutatni.':
      [
        'Keep it safe, because you can only delete your profile with it later. We cannot show this code again.',
        'Bewahre ihn gut auf, denn nur damit kannst du dein Profil später löschen. Wir können diesen Code nicht erneut anzeigen.',
      ],
  'Kerületek: {list}': ['Districts: {list}', 'Bezirke: {list}'],
  'Bemutatkozás': ['About me', 'Über mich'],
  'Munkák képei': ['Photos of work', 'Fotos von Arbeiten'],
  'Profil törlése': ['Delete profile', 'Profil löschen'],
  'Ügyfelek értékelései': ['Customer reviews', 'Kundenbewertungen'],
  'Értékelés': ['Rate', 'Bewerten'],
  'Még nincs értékelés.': ['No reviews yet.', 'Noch keine Bewertungen.'],
  'Telefonszám': ['Phone number', 'Telefonnummer'],
  'Nincsenek feltöltött munkaképek.': [
    'No work photos uploaded.',
    'Keine Arbeitsfotos hochgeladen.',
  ],
  'Értékelés: {name}': ['Review: {name}', 'Bewertung: {name}'],
  'Neved': ['Your name', 'Dein Name'],
  'Csillagok:': ['Stars:', 'Sterne:'],
  'Vélemény...': ['Your opinion...', 'Deine Meinung...'],
  'Az értékelésre az ÁSZF szabályai vonatkoznak': [
    'Reviews are subject to the Terms and Conditions',
    'Für Bewertungen gelten die AGB',
  ],
  'Írd be a neved és a véleményed!': [
    'Enter your name and your opinion!',
    'Gib deinen Namen und deine Meinung ein!',
  ],
  'Profil törlése: {name}': [
    'Delete profile: {name}',
    'Profil löschen: {name}',
  ],
  'A profilod, a képeid és az értékeléseid véglegesen törlődnek. A megerősítéshez add meg a jelszavadat:':
      [
        'Your profile, your photos and your reviews will be permanently deleted. Enter your password to confirm:',
        'Dein Profil, deine Fotos und deine Bewertungen werden endgültig gelöscht. Gib zur Bestätigung dein Passwort ein:',
      ],
  'Add meg a regisztrációkor kapott törlési kódot:': [
    'Enter the deletion code you received at registration:',
    'Gib den bei der Registrierung erhaltenen Löschcode ein:',
  ],
  'Jelszó': ['Password', 'Passwort'],
  'Törlési kód (pl. FM-XXXXXXXX)': [
    'Deletion code (e.g. FM-XXXXXXXX)',
    'Löschcode (z. B. FM-XXXXXXXX)',
  ],
  'Csak a saját profilodat törölheted. Lépj be a fiókoddal!': [
    'You can only delete your own profile. Log in with your account!',
    'Du kannst nur dein eigenes Profil löschen. Melde dich mit deinem Konto an!',
  ],
  'Add meg a jelszavadat a törléshez.': [
    'Enter your password to delete.',
    'Gib zum Löschen dein Passwort ein.',
  ],
  'Hibás kód! Csak a saját profilodat törölheted.': [
    'Wrong code! You can only delete your own profile.',
    'Falscher Code! Du kannst nur dein eigenes Profil löschen.',
  ],
  'Szakember belépés': ['Professional log in', 'Anmeldung für Fachleute'],
  'Ügyfelként nem kell belépned. Ez csak a regisztrált szakembereknek kell, a saját profil kezeléséhez.':
      [
        'Customers do not need to log in. This is only for registered professionals, to manage their own profile.',
        'Als Kunde musst du dich nicht anmelden. Das ist nur für registrierte Fachleute, um ihr eigenes Profil zu verwalten.',
      ],
  'E-mail cím': ['Email address', 'E-Mail-Adresse'],
  'Elfelejtett jelszó': ['Forgot password', 'Passwort vergessen'],
  'Add meg a regisztrációkor használt e-mail címet.': [
    'Enter the email address you used to register.',
    'Gib die bei der Registrierung verwendete E-Mail-Adresse ein.',
  ],
  'Add meg a jelszavadat.': ['Enter your password.', 'Gib dein Passwort ein.'],
  'Írd be fent az e-mail címedet, és utána kérj új jelszót.': [
    'Enter your email address above, then request a new password.',
    'Gib oben deine E-Mail-Adresse ein und fordere dann ein neues Passwort an.',
  ],
  'Ha ez az e-mail cím regisztrálva van, elküldtük a jelszó visszaállító levelet. Nézd meg a spam mappát is.':
      [
        'If this email address is registered, we have sent a password reset email. Check your spam folder too.',
        'Wenn diese E-Mail-Adresse registriert ist, haben wir eine E-Mail zum Zurücksetzen des Passworts gesendet. Schau auch im Spam-Ordner nach.',
      ],
  'Új szakember regisztrációja': [
    'Register as a professional',
    'Als Fachkraft registrieren',
  ],
  'Név': ['Name', 'Name'],
  'Szakma / Szolgáltatás': ['Trade / Service', 'Beruf / Dienstleistung'],
  'Mely kerületekben vállalsz munkát?': [
    'In which districts do you work?',
    'In welchen Bezirken arbeitest du?',
  ],
  'E-mail cím (ezzel fogsz belépni)': [
    'Email address (you will log in with this)',
    'E-Mail-Adresse (damit meldest du dich an)',
  ],
  'Valódi E-mail cím': ['A real email address', 'Eine echte E-Mail-Adresse'],
  'Jelszó (legalább 8 karakter)': [
    'Password (at least 8 characters)',
    'Passwort (mindestens 8 Zeichen)',
  ],
  'Jelszó még egyszer': ['Repeat password', 'Passwort wiederholen'],
  'Rövid leírás': ['Short description', 'Kurzbeschreibung'],
  'Elolvastam és elfogadom az ÁSZF-et és az adatvédelmi tájékoztatót. Tudomásul veszem, hogy a nevem, telefonszámom, képeim és a profilom adatai az appban nyilvánosan megjelennek.':
      [
        'I have read and accept the Terms and Conditions and the privacy notice. I understand that my name, phone number, photos and profile details will be publicly visible in the app.',
        'Ich habe die AGB und die Datenschutzerklärung gelesen und akzeptiere sie. Mir ist bekannt, dass mein Name, meine Telefonnummer, meine Fotos und meine Profildaten in der App öffentlich sichtbar sind.',
      ],
  'ÁSZF és adatvédelmi tájékoztató megnyitása': [
    'Open Terms and Conditions and privacy notice',
    'AGB und Datenschutzerklärung öffnen',
  ],
  'Regisztráció elküldése': ['Submit registration', 'Registrierung absenden'],
  'Profilkép kiválasztása (Galéria)': [
    'Choose profile photo (Gallery)',
    'Profilbild auswählen (Galerie)',
  ],
  'Munkák képei a galériából:': [
    'Photos of your work from the gallery:',
    'Fotos deiner Arbeiten aus der Galerie:',
  ],
  'Még nincs munkakép hozzáadva.': [
    'No work photos added yet.',
    'Noch keine Arbeitsfotos hinzugefügt.',
  ],
  'Munkakép hozzáadása ({n}/{max})': [
    'Add work photo ({n}/{max})',
    'Arbeitsfoto hinzufügen ({n}/{max})',
  ],
  'Nem sikerült megnyitni a galériát. Ellenőrizd az engedélyeket!': [
    'Could not open the gallery. Check the permissions!',
    'Die Galerie konnte nicht geöffnet werden. Prüfe die Berechtigungen!',
  ],
  'A profilkép feltöltése kötelező!': [
    'A profile photo is required!',
    'Ein Profilbild ist erforderlich!',
  ],
  'Add meg a teljes neved!': [
    'Enter your full name!',
    'Gib deinen vollständigen Namen ein!',
  ],
  'A név legfeljebb 80 karakter lehet!': [
    'The name can be at most 80 characters!',
    'Der Name darf höchstens 80 Zeichen lang sein!',
  ],
  'Érvénytelen telefonszám!': [
    'Invalid phone number!',
    'Ungültige Telefonnummer!',
  ],
  'Érvénytelen e-mail cím!': [
    'Invalid email address!',
    'Ungültige E-Mail-Adresse!',
  ],
  'Válassz ki legalább egy kerületet!': [
    'Select at least one district!',
    'Wähle mindestens einen Bezirk aus!',
  ],
  'A jelszó legalább 8 karakter legyen!': [
    'The password must be at least 8 characters!',
    'Das Passwort muss mindestens 8 Zeichen lang sein!',
  ],
  'A két jelszó nem egyezik!': [
    'The two passwords do not match!',
    'Die beiden Passwörter stimmen nicht überein!',
  ],
  'A regisztrációhoz el kell fogadnod az ÁSZF-et és az adatvédelmi tájékoztatót!':
      [
        'To register you must accept the Terms and Conditions and the privacy notice!',
        'Für die Registrierung musst du die AGB und die Datenschutzerklärung akzeptieren!',
      ],
  'Jogi tudnivalók': ['Legal information', 'Rechtliches'],
  'ÁSZF': ['Terms', 'AGB'],
  'Adatvédelem': ['Privacy', 'Datenschutz'],
  'Általános Szerződési Feltételek': [
    'Terms and Conditions',
    'Allgemeine Geschäftsbedingungen',
  ],
  'Adatvédelmi tájékoztató': ['Privacy notice', 'Datenschutzerklärung'],
  'Verzió: {version}': ['Version: {version}', 'Version: {version}'],
  'A jogi szövegek magyar nyelven érvényesek.': [
    'The legal texts are valid in Hungarian.',
    'Die Rechtstexte gelten in ungarischer Sprache.',
  ],
  'Gyakori kérdések': ['FAQ', 'Häufige Fragen'],
  'Nyelv': ['Language', 'Sprache'],
  'Általános szerződési feltételek': [
    'General terms and conditions',
    'Allgemeine Geschäftsbedingungen',
  ],
  'Hogyan kezeljük az adataidat': [
    'How we handle your data',
    'Wie wir deine Daten verarbeiten',
  ],
  'Kérdésed van?': ['Have a question?', 'Hast du eine Frage?'],
  'Hívj minket, szívesen segítünk.': [
    'Call us, we are happy to help.',
    'Ruf uns an, wir helfen gern.',
  ],
  'Nem találtad a választ?': [
    'Did not find the answer?',
    'Keine Antwort gefunden?',
  ],
  'Nyelv kiválasztása': ['Choose language', 'Sprache wählen'],
  'A szakemberek saját szövegei (név, bemutatkozás) azon a nyelven látszanak, amelyiken megadták. Az ÁSZF és az adatvédelmi tájékoztató magyarul érvényes.':
      [
        'Professionals\' own texts (name, introduction) appear in the language they were written in. The Terms and Conditions and the privacy notice are valid in Hungarian.',
        'Die eigenen Texte der Fachleute (Name, Vorstellung) erscheinen in der Sprache, in der sie verfasst wurden. Die AGB und die Datenschutzerklärung gelten in ungarischer Sprache.',
      ],
  'Vízszerelő': ['Plumber', 'Installateur'],
  'Villanyszerelő': ['Electrician', 'Elektriker'],
  'Klímaszerelő': ['AC technician', 'Klimatechniker'],
  'Fűtésszerelő': ['Heating engineer', 'Heizungsinstallateur'],
  'Festő': ['Painter', 'Maler'],
  'Burkoló': ['Tiler', 'Fliesenleger'],
  'Asztalos': ['Carpenter', 'Tischler'],
  'Duguláselhárító': ['Drain cleaner', 'Rohrreiniger'],
  'Redőnyös': ['Shutter installer', 'Rollladenbauer'],
  'Zár-, és biztonságtechnika': [
    'Locks and security systems',
    'Schloss- und Sicherheitstechnik',
  ],
  'Kertész / Fakivágás': ['Gardener / Tree felling', 'Gärtner / Baumfällung'],
  'Kárpitos': ['Upholsterer', 'Polsterer'],
  'Kőműves': ['Bricklayer', 'Maurer'],
  'Takarító': ['Cleaner', 'Reinigungskraft'],
  'Valami hiba történt, próbáld újra!': [
    'Something went wrong, please try again!',
    'Etwas ist schiefgelaufen, bitte versuche es erneut!',
  ],
  'A szakember már nem található.': [
    'The professional could no longer be found.',
    'Die Fachkraft wurde nicht mehr gefunden.',
  ],
  'A belépés csak az éles verzióban van.': [
    'Login is only available in the live version.',
    'Die Anmeldung gibt es nur in der Live-Version.',
  ],
  'Az értékelés 1 és 5 csillag között lehet.': [
    'The rating must be between 1 and 5 stars.',
    'Die Bewertung muss zwischen 1 und 5 Sternen liegen.',
  ],
  'Ezzel az e-mail címmel már regisztráltak.': [
    'This email address is already registered.',
    'Diese E-Mail-Adresse ist bereits registriert.',
  ],
  'Érvénytelen e-mail cím.': [
    'Invalid email address.',
    'Ungültige E-Mail-Adresse.',
  ],
  'A jelszó túl gyenge, válassz hosszabbat.': [
    'The password is too weak, choose a longer one.',
    'Das Passwort ist zu schwach, wähle ein längeres.',
  ],
  'Hibás e-mail cím vagy jelszó.': [
    'Wrong email address or password.',
    'Falsche E-Mail-Adresse oder falsches Passwort.',
  ],
  'Ez a fiók le van tiltva.': [
    'This account has been disabled.',
    'Dieses Konto ist gesperrt.',
  ],
  'Túl sok próbálkozás, várj egy kicsit, és próbáld újra.': [
    'Too many attempts, wait a moment and try again.',
    'Zu viele Versuche, warte einen Moment und versuche es erneut.',
  ],
  'Nincs internetkapcsolat.': [
    'No internet connection.',
    'Keine Internetverbindung.',
  ],
  'Biztonsági okból lépj be újra, és próbáld újra.': [
    'For security reasons, log in again and retry.',
    'Aus Sicherheitsgründen melde dich erneut an und versuche es noch einmal.',
  ],
  'Ez a belépési mód nincs bekapcsolva a Firebase-ben.': [
    'This login method is not enabled in Firebase.',
    'Diese Anmeldemethode ist in Firebase nicht aktiviert.',
  ],
  'Belépési hiba ({code}).': [
    'Login error ({code}).',
    'Anmeldefehler ({code}).',
  ],
  'Nincs jogosultságod ehhez a művelethez.': [
    'You do not have permission for this action.',
    'Du hast keine Berechtigung für diese Aktion.',
  ],
  'Nincs internetkapcsolat, próbáld újra.': [
    'No internet connection, please try again.',
    'Keine Internetverbindung, bitte versuche es erneut.',
  ],
  'A keresett adat nem található.': [
    'The requested data was not found.',
    'Die gesuchten Daten wurden nicht gefunden.',
  ],
  'Szerverhiba ({code}), próbáld újra.': [
    'Server error ({code}), please try again.',
    'Serverfehler ({code}), bitte versuche es erneut.',
  ],
  'A jelszó legalább 8 karakter legyen.': [
    'The password must be at least 8 characters.',
    'Das Passwort muss mindestens 8 Zeichen lang sein.',
  ],
  'A saját profilodat nem értékelheted.': [
    'You cannot review your own profile.',
    'Du kannst dein eigenes Profil nicht bewerten.',
  ],
  'Ezt a szakembert már értékelted.': [
    'You have already reviewed this professional.',
    'Du hast diese Fachkraft bereits bewertet.',
  ],
  'Ennyien találtak meg az appban': [
    'People who found you in the app',
    'So viele haben dich in der App gefunden',
  ],
  'Profilmegtekintés': ['Profile views', 'Profilaufrufe'],
  'Híváskattintás': ['Call button taps', 'Klicks auf Anrufen'],
  'ebben a hónapban · összesen {total}': [
    'this month · {total} in total',
    'diesen Monat · insgesamt {total}',
  ],
  'Egy ember naponta egyszer számít egy megtekintésnek és egyszer egy híváskattintásnak. Azt nem látjuk, hogy a hívás sikerült-e. Ezt a kártyát csak te látod.':
      [
        'One person counts once per day as a view and once as a call tap. We cannot see whether a call was answered. Only you can see this card.',
        'Eine Person zählt pro Tag einmal als Aufruf und einmal als Anruf-Klick. Wir sehen nicht, ob ein Anruf angenommen wurde. Nur du siehst diese Karte.',
      ],
  'Nem sikerült lekérni a számokat.': [
    'Could not load the numbers.',
    'Die Zahlen konnten nicht geladen werden.',
  ],
  'Újra': ['Retry', 'Erneut'],
  'Frissítés': ['Refresh', 'Aktualisieren'],
  'Hirdetés': ['Ad', 'Anzeige'],
};

// ---------------------------------------------------------------------------
// 2. MODELLEK
// ---------------------------------------------------------------------------

class Review {
  final String authorName;
  final String comment;
  final int rating; // 1-5
  final String date;

  /// Az értékelés azonosítója (a Firebase-ben az értékelő felhasználó azonosítója).
  final String id;

  const Review({
    this.id = '',
    required this.authorName,
    required this.comment,
    required this.rating,
    required this.date,
  });
}

class Expert {
  final String id;
  final String name;
  final String prof;
  final List<String> dists;
  final String phone;
  final String email;
  final String bio;
  final String avatar; // hálózati URL vagy helyi fájl útvonal
  final String badge;
  final List<String> workPhotos;
  final List<Review> reviews;
  int profileViews;
  int callClicks;

  /// Összesített értékelés. A Firebase-ben az adatlap tárolja, így a lista nem
  /// tölti be egyenként az összes értékelést.
  final int ratingSum;
  final int ratingCount;

  /// A regisztráció ideje, és az utolsó fizetett időszak vége. A fizetett
  /// időszakot csak a szerver állíthatja be (a biztonsági szabályok ezt
  /// tiltják az appnak).
  final DateTime? createdAt;
  final DateTime? paidUntil;

  Expert({
    required this.id,
    required this.name,
    required this.prof,
    required this.dists,
    required this.phone,
    required this.email,
    required this.bio,
    required this.avatar,
    required this.badge,
    required this.workPhotos,
    required this.reviews,
    this.profileViews = 0,
    this.callClicks = 0,
    this.ratingSum = 0,
    this.ratingCount = 0,
    this.createdAt,
    this.paidUntil,
  });

  /// A próbaidő vége, vagy null, ha nem ismerjük a regisztráció idejét.
  DateTime? get trialEnds => createdAt?.add(const Duration(days: kTrialDays));

  /// Eddig látható a profil: a próbaidő vagy a fizetett időszak vége, amelyik
  /// később van.
  DateTime? get visibleUntil {
    final trial = trialEnds;
    final paid = paidUntil;
    if (trial == null) return paid;
    if (paid != null && paid.isAfter(trial)) return paid;
    return trial;
  }

  bool isPaidAt(DateTime now) => paidUntil != null && paidUntil!.isAfter(now);

  /// Megjelenik-e a profil a listában. Amíg a fizetés nincs bekapcsolva,
  /// mindig igen.
  bool isVisibleAt(DateTime now) {
    if (!kEnforcePayment) return true;
    final until = visibleUntil;
    return until == null || now.isBefore(until);
  }

  /// Az értékelések száma.
  int get reviewCount => reviews.isNotEmpty ? reviews.length : ratingCount;

  /// Az értékelések átlaga, vagy null, ha még nincs értékelés.
  double? get rating {
    if (reviews.isNotEmpty) {
      final sum = reviews.fold<int>(0, (s, r) => s + r.rating);
      return sum / reviews.length;
    }
    if (ratingCount > 0) return ratingSum / ratingCount;
    return null;
  }

  String get ratingText => rating == null ? 'Új' : rating!.toStringAsFixed(1);
}

/// Az űrlapról összegyűjtött adatok egy új regisztrációhoz.
class NewExpertData {
  final String name;
  final String prof;
  final List<String> dists;
  final String phone;
  final String email;
  final String bio;
  final String avatarPath;
  final List<String> workPhotoPaths;

  /// Az elfogadott ÁSZF / adatvédelmi tájékoztató verziója (kLegalVersion).
  /// Szerverrel a regisztráció időpontjával együtt kell eltárolni.
  final String acceptedLegalVersion;

  /// A belépéshez választott jelszó (csak Firebase-nél).
  final String? password;

  const NewExpertData({
    required this.name,
    required this.prof,
    required this.dists,
    required this.phone,
    required this.email,
    required this.bio,
    required this.avatarPath,
    required this.workPhotoPaths,
    required this.acceptedLegalVersion,
    this.password,
  });
}

class RegistrationResult {
  final Expert expert;

  /// Csak a helyi demó verzióban van törlési kód, Firebase-nél null
  /// (ott a belépett szakember a jelszavával töröl).
  final String? deleteCode;

  /// Igaz, ha a megerősítő e-mailt sikerült elküldeni (csak Firebase-nél).
  final bool verificationEmailSent;
  const RegistrationResult(
    this.expert,
    this.deleteCode, {
    this.verificationEmailSent = false,
  });
}

/// Felhasználónak is megmutatható hiba az adatrétegből.
class RepositoryException implements Exception {
  final String message;
  const RepositoryException(this.message);

  @override
  String toString() => message;
}

String errorText(Object error) => error is RepositoryException
    ? error.message
    : 'Valami hiba történt, próbáld újra!';

// ---------------------------------------------------------------------------
// 3. ADATRÉTEG
// ---------------------------------------------------------------------------

abstract class ExpertRepository {
  /// Admin jogosultság. Szerverrel: a bejelentkezett felhasználó szerepköre.
  bool get isAdmin;

  /// Igaz, ha a szakemberek e-mail címmel és jelszóval lépnek be (Firebase).
  /// Hamis esetén a profil törléséhez a regisztrációkor kapott kód kell.
  bool get supportsLogin;

  /// A bejelentkezett szakember azonosítója, vagy null.
  ValueListenable<String?> get loggedInExpertId;

  /// Kezelheti-e (törölheti-e) a mostani felhasználó ezt a profilt.
  bool canManage(String expertId);

  Future<List<Expert>> fetchExperts();
  Future<List<Review>> fetchReviews(String expertId);
  Future<RegistrationResult> register(NewExpertData data);
  Future<void> signIn(String email, String password);
  Future<void> signOut();
  Future<void> sendPasswordReset(String email);
  Future<void> deleteExpert(String id, {String? deleteCode, String? password});
  Future<Expert> addReview(String expertId, Review review);
  Future<Expert> deleteReview(String expertId, String reviewId);
  Future<void> trackProfileView(String expertId);
  Future<void> trackCall(String expertId);
  Future<ExpertStats> fetchStats(String expertId);
  Future<List<AdBanner>> fetchAds();
  Future<void> trackAdView(String adId);
  Future<void> trackAdClick(String adId);
}

/// Egy hirdetés (reklámkártya), amit a Firebase konzolban veszel fel.
class AdBanner {
  final String id;
  final String imageUrl;
  final String linkUrl;
  final String title;

  const AdBanner({
    required this.id,
    required this.imageUrl,
    required this.linkUrl,
    required this.title,
  });
}

/// A szakember saját statisztikája: ebben a hónapban és összesen.
class ExpertStats {
  final int viewsMonth;
  final int viewsTotal;
  final int callsMonth;
  final int callsTotal;

  const ExpertStats({
    required this.viewsMonth,
    required this.viewsTotal,
    required this.callsMonth,
    required this.callsTotal,
  });
}

/// Memóriában tárolt megoldás. Az app újraindításakor minden elvész,
/// ezt váltja majd ki a szerver.
class LocalExpertRepository implements ExpertRepository {
  int _counter = 0;

  // DEMÓ adatok: éles verzióból ezeket el kell távolítani.
  final List<Expert> _experts = [
    Expert(
      id: 'demo-1',
      name: 'Kovács Péter',
      prof: 'Vízszerelő',
      dists: ['XI. kerület', 'XII. kerület', 'I. kerület'],
      phone: '+36305551234',
      email: 'kovacs.peter@fixmester.hu',
      badge: 'Ellenőrzött szakember',
      bio:
          '20 év tapasztalat csőtörés elhárításban és fürdőszoba felújításban.',
      avatar: 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=150&auto=format&fit=crop&q=80',
      workPhotos: [
        'https://images.unsplash.com/photo-1581092160607-ee22621dd758?w=500&auto=format&fit=crop&q=60',
        'https://images.unsplash.com/photo-1542013936693-8846383c0abd?w=500&auto=format&fit=crop&q=60',
      ],
      reviews: [
        const Review(
          authorName: 'Nagy Anna',
          comment: 'Nagyon pontos és precíz munkát végzett!',
          rating: 5,
          date: '2026.05.12',
        ),
      ],
      profileViews: 120,
      callClicks: 28,
    ),
    Expert(
      id: 'demo-2',
      name: 'Molnár Ferenc',
      prof: 'Kertész / Fakivágás',
      dists: ['II. kerület', 'XII. kerület', 'XI. kerület'],
      phone: '+36708884321',
      email: 'molnar.ferenc@fixmester.hu',
      badge: 'Ellenőrzött szakember',
      bio: 'Veszélyes fakivágás alpinista technikával, gallyazás és kertfenntartás.',
      avatar: 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=150&auto=format&fit=crop&q=80',
      workPhotos: [
        'https://images.unsplash.com/photo-1589939705384-5185137a7f0f?w=500&auto=format&fit=crop&q=60',
      ],
      reviews: [
        const Review(
          authorName: 'Kovács Judit',
          comment: 'Gyorsan és biztonságosan kivágták a nagy diófát.',
          rating: 5,
          date: '2026.06.02',
        ),
      ],
      profileViews: 95,
      callClicks: 22,
    ),
  ];

  // Szakember azonosító -> titkos törlési kód (demo kódok a seed adatokhoz).
  final Map<String, String> _deleteCodes = {
    'demo-1': 'FM-REF-001',
    'demo-2': 'FM-REF-002',
  };

  Future<void> _latency() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  String _newCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    final part = List.generate(
      8,
      (_) => chars[rnd.nextInt(chars.length)],
    ).join();
    return 'FM-$part';
  }

  Expert _find(String id) {
    final index = _experts.indexWhere((e) => e.id == id);
    if (index == -1) {
      throw const RepositoryException('A szakember már nem található.');
    }
    return _experts[index];
  }

  @override
  bool get isAdmin => kDevAdmin && kDebugMode;

  @override
  bool get supportsLogin => false;

  @override
  final ValueNotifier<String?> loggedInExpertId = ValueNotifier<String?>(null);

  @override
  bool canManage(String expertId) => true;

  @override
  Future<List<Expert>> fetchExperts() async {
    await _latency();
    return List<Expert>.of(_experts);
  }

  @override
  Future<List<Review>> fetchReviews(String expertId) async {
    await _latency();
    return List<Review>.of(_find(expertId).reviews);
  }

  @override
  Future<void> signIn(String email, String password) async {
    throw const RepositoryException('A belépés csak az éles verzióban van.');
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<void> sendPasswordReset(String email) async {
    throw const RepositoryException('A belépés csak az éles verzióban van.');
  }

  @override
  Future<RegistrationResult> register(NewExpertData d) async {
    await _latency();
    final expert = Expert(
      id: 'local-${DateTime.now().millisecondsSinceEpoch}-${_counter++}',
      name: d.name,
      prof: d.prof,
      dists: List<String>.of(d.dists),
      phone: d.phone,
      email: d.email,
      badge: 'Új regisztrált',
      bio: d.bio.isNotEmpty ? d.bio : 'Szakember leírása.',
      avatar: d.avatarPath,
      workPhotos: List<String>.of(d.workPhotoPaths),
      reviews: [],
      profileViews: 1,
    );
    final code = _newCode();
    _experts.insert(0, expert);
    _deleteCodes[expert.id] = code;
    return RegistrationResult(expert, code);
  }

  @override
  Future<void> deleteExpert(
    String id, {
    String? deleteCode,
    String? password,
  }) async {
    await _latency();
    final expert = _find(id);
    final ok =
        deleteCode != null &&
        deleteCode.trim().toUpperCase() == _deleteCodes[id];
    if (!isAdmin && !ok) {
      throw const RepositoryException(
        'Hibás kód! Csak a saját profilodat törölheted.',
      );
    }
    _experts.remove(expert);
    _deleteCodes.remove(id);
  }

  @override
  Future<Expert> addReview(String expertId, Review review) async {
    await _latency();
    if (review.authorName.trim().isEmpty || review.comment.trim().isEmpty) {
      throw const RepositoryException('Írd be a neved és a véleményed!');
    }
    if (review.rating < 1 || review.rating > 5) {
      throw const RepositoryException(
        'Az értékelés 1 és 5 csillag között lehet.',
      );
    }
    final expert = _find(expertId);
    expert.reviews.insert(0, review);
    return expert;
  }

  @override
  Future<void> trackProfileView(String expertId) async {
    _find(expertId).profileViews++;
  }

  @override
  Future<void> trackCall(String expertId) async {
    _find(expertId).callClicks++;
  }

  @override
  Future<ExpertStats> fetchStats(String expertId) async {
    final e = _find(expertId);
    return ExpertStats(
      viewsMonth: e.profileViews,
      viewsTotal: e.profileViews,
      callsMonth: e.callClicks,
      callsTotal: e.callClicks,
    );
  }

  @override
  Future<Expert> deleteReview(String expertId, String reviewId) async {
    throw const RepositoryException(
      'Az értékelés törlése csak az éles változatban érhető el.',
    );
  }

  @override
  Future<List<AdBanner>> fetchAds() async => const [];

  @override
  Future<void> trackAdView(String adId) async {}

  @override
  Future<void> trackAdClick(String adId) async {}
}

/// Éles adatréteg: Firebase Authentication + Cloud Firestore + Cloud Storage.
///
/// Az adatbázis felépítése:
///   experts/{uid}                nyilvános profil (az azonosító a szakember uid-ja)
///   experts/{uid}/reviews/{uid}  értékelések (az azonosító az értékelő uid-ja,
///                                így egy felhasználó csak egyszer értékelhet)
///   expertsPrivate/{uid}         nem nyilvános adatok (e-mail, elfogadott ÁSZF)
///   Storage: experts/{uid}/...   a szakember képei
///
/// A szakemberek e-mail címmel és jelszóval lépnek be. Az ügyfelek névtelen
/// (anonymous) belépést kapnak, ez csak az értékeléshez kell, és nem kérdez
/// semmit. A hozzáférést a firestore.rules és a storage.rules védi.
class FirebaseExpertRepository implements ExpertRepository {
  FirebaseExpertRepository() {
    // A Firebase által küldött levelek (megerősítés, új jelszó) magyarul.
    unawaited(_auth.setLanguageCode('hu').catchError((_) {}));
    _auth.authStateChanges().listen(_onAuthChanged);
    _onAuthChanged(_auth.currentUser);
  }

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  @override
  final _ExpertIdNotifier loggedInExpertId = _ExpertIdNotifier();

  /// Admin az, akinek a belépési azonosítójával van dokumentum az `admins`
  /// gyűjteményben. A jogot a Firestore szabályai ellenőrzik, az app csak
  /// ennek megfelelően mutatja az admin felületet.
  bool _isAdmin = false;

  void _onAuthChanged(User? user) {
    final signedInExpert = (user == null || user.isAnonymous) ? null : user.uid;
    if (signedInExpert == null && _isAdmin) {
      _isAdmin = false;
      loggedInExpertId.ping();
    }
    loggedInExpertId.value = signedInExpert;
    if (signedInExpert != null) unawaited(_checkAdmin(signedInExpert));
  }

  Future<void> _checkAdmin(String uid) async {
    var admin = false;
    try {
      admin = (await _db.collection('admins').doc(uid).get()).exists;
    } catch (_) {
      admin = false;
    }
    if (_auth.currentUser?.uid != uid) return;
    if (admin != _isAdmin) {
      _isAdmin = admin;
      loggedInExpertId.ping();
    }
  }

  @override
  bool get isAdmin => _isAdmin;

  @override
  bool get supportsLogin => true;

  @override
  bool canManage(String expertId) =>
      _isAdmin || loggedInExpertId.value == expertId;

  DocumentReference<Map<String, dynamic>> _expertRef(String id) =>
      _db.collection('experts').doc(id);

  /// Hibák lefordítása magyar, a felhasználónak megmutatható üzenetre.
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on RepositoryException {
      rethrow;
    } on FirebaseAuthException catch (e) {
      throw RepositoryException(_authMessage(e));
    } on FirebaseException catch (e) {
      throw RepositoryException(_firebaseMessage(e));
    }
  }

  String _authMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'Ezzel az e-mail címmel már regisztráltak.';
      case 'invalid-email':
        return 'Érvénytelen e-mail cím.';
      case 'weak-password':
        return 'A jelszó túl gyenge, válassz hosszabbat.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Hibás e-mail cím vagy jelszó.';
      case 'user-disabled':
        return 'Ez a fiók le van tiltva.';
      case 'too-many-requests':
        return 'Túl sok próbálkozás, várj egy kicsit, és próbáld újra.';
      case 'network-request-failed':
        return 'Nincs internetkapcsolat.';
      case 'requires-recent-login':
        return 'Biztonsági okból lépj be újra, és próbáld újra.';
      case 'operation-not-allowed':
        return 'Ez a belépési mód nincs bekapcsolva a Firebase-ben.';
      default:
        return trp('Belépési hiba ({code}).', {'code': e.code});
    }
  }

  String _firebaseMessage(FirebaseException e) {
    switch (e.code) {
      case 'permission-denied':
      case 'unauthorized':
      case 'unauthenticated':
        return 'Nincs jogosultságod ehhez a művelethez.';
      case 'unavailable':
      case 'network-request-failed':
        return 'Nincs internetkapcsolat, próbáld újra.';
      case 'not-found':
      case 'object-not-found':
        return 'A keresett adat nem található.';
      default:
        return trp('Szerverhiba ({code}), próbáld újra.', {'code': e.code});
    }
  }

  /// A névtelen belépés az ügyfeleknek kell az értékeléshez.
  Future<User> _ensureUser() async {
    final current = _auth.currentUser;
    if (current != null) return current;
    final cred = await _guard(() => _auth.signInAnonymously());
    return cred.user!;
  }

  Expert _expertFromMap(String id, Map<String, dynamic> m) {
    int number(String key) => (m[key] as num?)?.toInt() ?? 0;
    List<String> texts(String key) =>
        ((m[key] as List?) ?? const []).map((e) => e.toString()).toList();
    DateTime? date(String key) {
      final v = m[key];
      return v is Timestamp ? v.toDate() : null;
    }

    return Expert(
      id: id,
      name: (m['name'] as String?) ?? '',
      prof: (m['prof'] as String?) ?? '',
      dists: texts('dists'),
      phone: (m['phone'] as String?) ?? '',
      email: '', // az e-mail cím nem nyilvános
      bio: (m['bio'] as String?) ?? '',
      avatar: (m['avatarUrl'] as String?) ?? '',
      badge: (m['badge'] as String?) ?? 'Új regisztrált',
      workPhotos: texts('workPhotos'),
      reviews: [],
      profileViews: number('profileViews'),
      callClicks: number('callClicks'),
      ratingSum: number('ratingSum'),
      ratingCount: number('ratingCount'),
      createdAt: date('createdAt'),
      paidUntil: date('paidUntil'),
    );
  }

  @override
  Future<List<Expert>> fetchExperts() => _guard(() async {
    final snap = await _db
        .collection('experts')
        .orderBy('createdAt', descending: true)
        .limit(300)
        .get();
    return snap.docs.map((d) => _expertFromMap(d.id, d.data())).toList();
  });

  @override
  Future<List<Review>> fetchReviews(String expertId) => _guard(() async {
    final snap = await _expertRef(expertId)
        .collection('reviews')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .get();
    return snap.docs.map((d) {
      final m = d.data();
      return Review(
        id: d.id,
        authorName: (m['authorName'] as String?) ?? '',
        comment: (m['comment'] as String?) ?? '',
        rating: (m['rating'] as num?)?.toInt() ?? 0,
        date: (m['date'] as String?) ?? '',
      );
    }).toList();
  });

  Future<String> _upload(
    String uid,
    String name,
    String path,
    List<Reference> uploaded,
  ) async {
    final ref = _storage.ref('experts/$uid/$name.jpg');
    final isPng = path.toLowerCase().endsWith('.png');
    await ref.putFile(
      File(path),
      SettableMetadata(contentType: isPng ? 'image/png' : 'image/jpeg'),
    );
    uploaded.add(ref);
    return ref.getDownloadURL();
  }

  @override
  Future<RegistrationResult> register(NewExpertData d) => _guard(() async {
    final password = d.password;
    if (password == null || password.length < 8) {
      throw const RepositoryException('A jelszó legalább 8 karakter legyen.');
    }
    final email = d.email.trim();
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = cred.user!;
    final uid = user.uid;
    final uploaded = <Reference>[];
    try {
      final avatarUrl = await _upload(uid, 'avatar', d.avatarPath, uploaded);
      final photoUrls = <String>[];
      for (var i = 0; i < d.workPhotoPaths.length; i++) {
        photoUrls.add(
          await _upload(uid, 'work_$i', d.workPhotoPaths[i], uploaded),
        );
      }
      final bio = d.bio.isNotEmpty ? d.bio : 'Szakember leírása.';

      final batch = _db.batch();
      batch.set(_expertRef(uid), {
        'name': d.name,
        'prof': d.prof,
        'dists': d.dists,
        'phone': d.phone,
        'bio': bio,
        'avatarUrl': avatarUrl,
        'workPhotos': photoUrls,
        'badge': 'Új regisztrált',
        'ratingSum': 0,
        'ratingCount': 0,
        'profileViews': 0,
        'callClicks': 0,
        'createdAt': FieldValue.serverTimestamp(),
      });
      batch.set(_db.collection('expertsPrivate').doc(uid), {
        'email': email,
        'acceptedLegalVersion': d.acceptedLegalVersion,
        'acceptedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();

      // Megerősítő e-mail. Ha nem sikerül elküldeni, a regisztráció akkor is
      // érvényes marad.
      var verificationSent = false;
      try {
        await user.sendEmailVerification();
        verificationSent = true;
      } catch (_) {}

      final expert = Expert(
        id: uid,
        name: d.name,
        prof: d.prof,
        dists: List<String>.of(d.dists),
        phone: d.phone,
        email: '',
        bio: bio,
        avatar: avatarUrl,
        badge: 'Új regisztrált',
        workPhotos: photoUrls,
        reviews: [],
        createdAt: DateTime.now(),
      );
      return RegistrationResult(
        expert,
        null,
        verificationEmailSent: verificationSent,
      );
    } catch (_) {
      // Visszagörgetés: így az e-mail cím nem marad foglalt egy félkész profil
      // miatt.
      for (final ref in uploaded) {
        try {
          await ref.delete();
        } catch (_) {}
      }
      try {
        await user.delete();
      } catch (_) {}
      rethrow;
    }
  });

  @override
  Future<void> signIn(String email, String password) => _guard(() async {
    await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  });

  @override
  Future<void> signOut() => _guard(() async {
    await _auth.signOut();
  });

  @override
  Future<void> sendPasswordReset(String email) => _guard(() async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  });

  @override
  Future<void> deleteExpert(
    String id, {
    String? deleteCode,
    String? password,
  }) => _guard(() async {
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) {
      throw const RepositoryException(
        'Csak a saját profilodat törölheted. Lépj be a fiókoddal!',
      );
    }
    // Az admin más profilját jelszó nélkül törölheti (a szabályok ellenőrzik).
    final adminDelete = _isAdmin && user.uid != id;
    if (!adminDelete) {
      if (user.uid != id) {
        throw const RepositoryException(
          'Csak a saját profilodat törölheted. Lépj be a fiókoddal!',
        );
      }
      final email = user.email;
      if (password == null || password.isEmpty || email == null) {
        throw const RepositoryException('Add meg a jelszavadat a törléshez.');
      }
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: password),
      );
    }

    final expertRef = _expertRef(id);
    final reviews = (await expertRef.collection('reviews').get()).docs;
    // Az admin törlésénél a szabályok minden műveletnél lekérik az admin
    // dokumentumot, és egy csomagban legfeljebb 20 ilyen lekérés lehet.
    final chunk = adminDelete ? 15 : 400;

    // Az első csomagban törlődik a profil is, a szabályok ezt várják az
    // értékelések törléséhez.
    final first = _db.batch();
    for (final r in reviews.take(chunk)) {
      first.delete(r.reference);
    }
    first.delete(expertRef);
    first.delete(_db.collection('expertsPrivate').doc(id));
    await first.commit();

    for (var i = chunk; i < reviews.length; i += chunk) {
      final batch = _db.batch();
      for (final r in reviews.skip(i).take(chunk)) {
        batch.delete(r.reference);
      }
      await batch.commit();
    }

    try {
      for (final kind in ['views', 'calls']) {
        final events = (await expertRef.collection(kind).get()).docs;
        for (var i = 0; i < events.length; i += chunk) {
          final batch = _db.batch();
          for (final ev in events.skip(i).take(chunk)) {
            batch.delete(ev.reference);
          }
          await batch.commit();
        }
      }
    } catch (_) {}

    try {
      final files = await _storage.ref('experts/$id').listAll();
      for (final f in files.items) {
        await f.delete();
      }
    } catch (_) {}

    // Más fiókját a kliensből nem lehet törölni: az admin által törölt
    // szakember belépési fiókját a Firebase konzolban (Authentication) lehet
    // eltávolítani.
    if (!adminDelete) await user.delete();
  });

  @override
  Future<Expert> addReview(String expertId, Review review) => _guard(() async {
    final name = review.authorName.trim();
    final comment = review.comment.trim();
    if (name.isEmpty || comment.isEmpty) {
      throw const RepositoryException('Írd be a neved és a véleményed!');
    }
    if (review.rating < 1 || review.rating > 5) {
      throw const RepositoryException(
        'Az értékelés 1 és 5 csillag között lehet.',
      );
    }
    final user = await _ensureUser();
    if (user.uid == expertId) {
      throw const RepositoryException('A saját profilodat nem értékelheted.');
    }

    final expertRef = _expertRef(expertId);
    final reviewRef = expertRef.collection('reviews').doc(user.uid);

    final data = await _db.runTransaction<Map<String, dynamic>>((tx) async {
      final expertSnap = await tx.get(expertRef);
      final existing = await tx.get(reviewRef);
      if (!expertSnap.exists) {
        throw const RepositoryException('A szakember már nem található.');
      }
      if (existing.exists) {
        throw const RepositoryException('Ezt a szakembert már értékelted.');
      }
      final m = expertSnap.data()!;
      final newSum = ((m['ratingSum'] as num?)?.toInt() ?? 0) + review.rating;
      final newCount = ((m['ratingCount'] as num?)?.toInt() ?? 0) + 1;
      tx.set(reviewRef, {
        'authorName': name,
        'comment': comment,
        'rating': review.rating,
        'date': review.date,
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.update(expertRef, {'ratingSum': newSum, 'ratingCount': newCount});
      return {...m, 'ratingSum': newSum, 'ratingCount': newCount};
    });
    return _expertFromMap(expertId, data);
  });

  @override
  Future<void> trackProfileView(String expertId) =>
      _guard(() => _logEvent(expertId, 'views'));

  @override
  Future<void> trackCall(String expertId) =>
      _guard(() => _logEvent(expertId, 'calls'));

  /// Egy esemény naplózása. A dokumentum azonosítója a felhasználó azonosítója
  /// és a (UTC) nap, így egy ember naponta egyszer számít: a második
  /// próbálkozást a szabályok elutasítják, ez rendben van.
  Future<void> _logEvent(String expertId, String kind) async {
    final user = await _ensureUser();
    final now = DateTime.now().toUtc();
    final day =
        '${now.year}${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}';
    await _expertRef(expertId)
        .collection(kind)
        .doc('${user.uid}_$day')
        .set({'at': FieldValue.serverTimestamp()});
  }

  @override
  Future<ExpertStats> fetchStats(String expertId) => _guard(() async {
    await _ensureUser();
    final ref = _expertRef(expertId);
    final now = DateTime.now();
    final monthStart = Timestamp.fromDate(DateTime(now.year, now.month, 1));
    Future<int> count(Query<Map<String, dynamic>> q) async =>
        (await q.count().get()).count ?? 0;
    final views = ref.collection('views');
    final calls = ref.collection('calls');
    final r = await Future.wait([
      count(views),
      count(views.where('at', isGreaterThanOrEqualTo: monthStart)),
      count(calls),
      count(calls.where('at', isGreaterThanOrEqualTo: monthStart)),
    ]);
    return ExpertStats(
      viewsTotal: r[0],
      viewsMonth: r[1],
      callsTotal: r[2],
      callsMonth: r[3],
    );
  });

  /// Egy értékelés törlése (csak admin). Az értékelés és a szakember
  /// értékelés-összege egy tranzakcióban változik.
  @override
  Future<Expert> deleteReview(String expertId, String reviewId) =>
      _guard(() async {
        if (!_isAdmin) {
          throw const RepositoryException('Ehhez admin jog kell.');
        }
        final expertRef = _expertRef(expertId);
        final reviewRef = expertRef.collection('reviews').doc(reviewId);
        final data = await _db.runTransaction<Map<String, dynamic>>((tx) async {
          final expertSnap = await tx.get(expertRef);
          final reviewSnap = await tx.get(reviewRef);
          if (!expertSnap.exists) {
            throw const RepositoryException('A szakember már nem található.');
          }
          final m = expertSnap.data()!;
          if (!reviewSnap.exists) return m;
          final rating = (reviewSnap.data()!['rating'] as num?)?.toInt() ?? 0;
          var sum = ((m['ratingSum'] as num?)?.toInt() ?? 0) - rating;
          var count = ((m['ratingCount'] as num?)?.toInt() ?? 0) - 1;
          if (sum < 0) sum = 0;
          if (count < 0) count = 0;
          tx.delete(reviewRef);
          tx.update(expertRef, {'ratingSum': sum, 'ratingCount': count});
          return {...m, 'ratingSum': sum, 'ratingCount': count};
        });
        return _expertFromMap(expertId, data);
      });

  /// A most érvényes hirdetések (aktív, a kezdet és a vége között).
  @override
  Future<List<AdBanner>> fetchAds() => _guard(() async {
    final snap = await _db.collection('ads').get();
    final now = DateTime.now();
    final result = <AdBanner>[];
    for (final d in snap.docs) {
      final m = d.data();
      if (m['active'] != true) continue;
      final start = m['startAt'];
      final end = m['endAt'];
      if (start is Timestamp && start.toDate().isAfter(now)) continue;
      if (end is Timestamp && end.toDate().isBefore(now)) continue;
      final image = m['imageUrl'];
      if (image is! String || image.trim().isEmpty) continue;
      final link = m['linkUrl'];
      final title = m['title'];
      result.add(
        AdBanner(
          id: d.id,
          imageUrl: image.trim(),
          linkUrl: link is String ? link.trim() : '',
          title: title is String ? title.trim() : '',
        ),
      );
    }
    return result;
  });

  @override
  Future<void> trackAdView(String adId) => _guard(() async {
    await _ensureUser();
    await _db.collection('ads').doc(adId).update({
      'impressions': FieldValue.increment(1),
    });
  });

  @override
  Future<void> trackAdClick(String adId) => _guard(() async {
    await _ensureUser();
    await _db.collection('ads').doc(adId).update({
      'clicks': FieldValue.increment(1),
    });
  });
}

// ---------------------------------------------------------------------------
// 4. SEGÉDEK
// ---------------------------------------------------------------------------

String formatDate(DateTime n) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${n.year}.${two(n.month)}.${two(n.day)}';
}

String formatToday() => formatDate(DateTime.now());

/// Hálózati URL-t és helyi (galériából választott) fájlt is kezel.
/// Weben a kiválasztott kép blob-link, ezért ott mindig NetworkImage kell.
ImageProvider imageProviderFor(String path) {
  if (kIsWeb || path.startsWith('http')) {
    return NetworkImage(path);
  }
  return FileImage(File(path));
}

class AppImage extends StatelessWidget {
  final String path;
  final double? width;
  final double? height;
  final BoxFit fit;

  const AppImage({
    super.key,
    required this.path,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });

  @override
  Widget build(BuildContext context) {
    return Image(
      image: imageProviderFor(path),
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (context, error, stack) => Container(
        width: width,
        height: height,
        color: Colors.grey.shade200,
        alignment: Alignment.center,
        child: const Icon(Icons.broken_image_outlined, color: Colors.grey),
      ),
    );
  }
}

class ExpertAvatar extends StatelessWidget {
  final String path;
  final double radius;

  const ExpertAvatar({super.key, required this.path, required this.radius});

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: Colors.orange.shade100,
      child: ClipOval(
        child: AppImage(path: path, width: radius * 2, height: radius * 2),
      ),
    );
  }
}

class StarRow extends StatelessWidget {
  final int rating;
  final double size;

  const StarRow({super.key, required this.rating, this.size = 14});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        5,
        (i) => Icon(
          i < rating ? Icons.star : Icons.star_border,
          color: Colors.amber,
          size: size,
        ),
      ),
    );
  }
}

void showMessage(
  BuildContext context,
  String text, {
  Color color = Colors.black87,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Törlés',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Mégse'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Tárcsázó megnyitása. Ha nem sikerül, kiírja a számot, hogy kézzel is hívható legyen.
Future<void> dialNumber(BuildContext context, String phone) async {
  final number = phone.replaceAll(RegExp(r'[^\d+]'), '');
  var launched = false;
  try {
    launched = await launchUrl(Uri(scheme: 'tel', path: number));
  } catch (_) {
    launched = false;
  }

  if (!launched && context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nem sikerült tárcsázni'),
        content: SelectableText('${tr('Hívd a számot kézzel:')} $phone'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Rendben'),
          ),
        ],
      ),
    );
  }
}

/// Szakember hívása (a hívás számlálásával együtt).
Future<void> callExpert(
  BuildContext context,
  ExpertRepository repo,
  Expert expert,
) async {
  unawaited(repo.trackCall(expert.id).catchError((_) {}));
  await dialNumber(context, expert.phone);
}

/// Teljes képernyős képnézegető: lapozható, két ujjal nagyítható.
void openPhotoViewer(BuildContext context, List<String> photos, int index) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PhotoViewerScreen(photos: photos, initialIndex: index),
    ),
  );
}

class PhotoViewerScreen extends StatefulWidget {
  final List<String> photos;
  final int initialIndex;

  const PhotoViewerScreen({
    super.key,
    required this.photos,
    this.initialIndex = 0,
  });

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  late final PageController _controller;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _controller = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          '${_index + 1} / ${widget.photos.length}',
          style: const TextStyle(fontSize: 16),
        ),
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.photos.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (context, i) {
          return InteractiveViewer(
            minScale: 1,
            maxScale: 5,
            child: SizedBox.expand(
              child: AppImage(path: widget.photos[i], fit: BoxFit.contain),
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 5. KÉPERNYŐK
// ---------------------------------------------------------------------------

class FixMesterApp extends StatelessWidget {
  final ExpertRepository repository;

  const FixMesterApp({super.key, required this.repository});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FixMester',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.orange,
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        fontFamily: 'Roboto',
      ),
      home: SplashScreen(repository: repository),
    );
  }
}

// --- Splash ----------------------------------------------------------------

class SplashScreen extends StatefulWidget {
  final ExpertRepository repository;

  const SplashScreen({super.key, required this.repository});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => FixMesterHomePage(repository: widget.repository),
        ),
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.orange,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(25),
                    blurRadius: 10,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: const Text(
                'FM',
                style: TextStyle(
                  color: Colors.orange,
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'FixMester',
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Megbízható szakemberek a te kerületedben',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 40),
            const CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

// --- Főoldal ---------------------------------------------------------------

class FixMesterHomePage extends StatefulWidget {
  final ExpertRepository repository;

  const FixMesterHomePage({super.key, required this.repository});

  @override
  State<FixMesterHomePage> createState() => _FixMesterHomePageState();
}

class _FixMesterHomePageState extends State<FixMesterHomePage> {
  ExpertRepository get repo => widget.repository;

  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String _selectedProf = kAllProfessions;
  String _selectedDist = kAllDistricts;

  List<Expert> _experts = [];
  bool _loading = true;
  String? _error;
  AdBanner? _ad;

  static const _sheetShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  );

  @override
  void initState() {
    super.initState();
    repo.loggedInExpertId.addListener(_onAuthChange);
    appLang.addListener(_onLanguageChange);
    _load();
  }

  @override
  void dispose() {
    repo.loggedInExpertId.removeListener(_onAuthChange);
    appLang.removeListener(_onLanguageChange);
    _searchController.dispose();
    super.dispose();
  }

  void _onAuthChange() {
    if (mounted) setState(() {});
  }

  /// Nyelvváltáskor újraépül a főoldal, hogy a címkék és súgószövegek is
  /// átváltsanak.
  void _onLanguageChange() {
    if (mounted) setState(() {});
  }

  void _openMore() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const MoreScreen()));
  }

  Future<void> _openProfile() async {
    final myId = repo.loggedInExpertId.value;
    final mine = _experts.where((e) => e.id == myId);
    if (mine.isEmpty) {
      showMessage(
        context,
        tr('A profilod még nem töltődött be. Próbáld újra!'),
      );
      return;
    }
    await _openDetail(mine.first);
  }

  Future<void> _openLogin() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => LoginDialog(
        onSignIn: repo.signIn,
        onResetPassword: repo.sendPasswordReset,
      ),
    );
    if (ok == true && mounted) {
      showMessage(context, 'Sikeres belépés!', color: Colors.green);
    }
  }

  Future<void> _signOut() async {
    try {
      await repo.signOut();
      if (!mounted) return;
      showMessage(context, 'Kijelentkeztél.');
    } catch (e) {
      if (!mounted) return;
      showMessage(context, errorText(e), color: Colors.red);
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final list = await repo.fetchExperts();
      if (!mounted) return;
      setState(() {
        _experts = list;
        _loading = false;
        _error = null;
      });
      _loadAd();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent) {
          _error = 'A szakemberek betöltése nem sikerült. Próbáld újra!';
        }
      });
    }
  }

  /// A hirdetés nem fontos: ha nem sikerül betölteni, egyszerűen nem látszik.
  /// Ha több hirdetés fut, véletlenszerűen az egyik jelenik meg, és amíg
  /// érvényes, ugyanaz marad.
  Future<void> _loadAd() async {
    try {
      final ads = await repo.fetchAds();
      if (!mounted) return;
      final current = _ad;
      final same = current == null
          ? <AdBanner>[]
          : ads.where((a) => a.id == current.id).toList();
      setState(() {
        if (same.isNotEmpty) {
          _ad = same.first;
        } else {
          _ad = ads.isEmpty ? null : ads[Random().nextInt(ads.length)];
        }
      });
    } catch (_) {}
  }

  List<Expert> get _filtered {
    final q = _query.trim().toLowerCase();
    final now = DateTime.now();
    final myId = repo.loggedInExpertId.value;
    return _experts.where((e) {
      // A lejárt próbaidejű profil rejtett, kivéve a tulajdonosnak.
      if (e.id != myId && !repo.isAdmin && !e.isVisibleAt(now)) return false;
      final matchSearch =
          q.isEmpty ||
          e.name.toLowerCase().contains(q) ||
          e.prof.toLowerCase().contains(q);
      final matchProf =
          _selectedProf == kAllProfessions || e.prof == _selectedProf;
      final matchDist =
          _selectedDist == kAllDistricts || e.dists.contains(_selectedDist);
      return matchSearch && matchProf && matchDist;
    }).toList();
  }

  Future<void> _openRegistration() async {
    final result = await showModalBottomSheet<RegistrationResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: _sheetShape,
      builder: (_) => RegistrationSheet(
        onSubmit: repo.register,
        requirePassword: repo.supportsLogin,
      ),
    );
    if (result == null || !mounted) return;
    await _load(silent: true);
    if (!mounted) return;
    final code = result.deleteCode;
    if (code != null) {
      await _showDeleteCode(code);
    } else {
      await _showRegistered(result.verificationEmailSent);
    }
  }

  Future<void> _showRegistered(bool verificationSent) {
    final String verifyText = verificationSent
        ? '${tr('Küldtünk egy megerősítő e-mailt a megadott címre. Kattints a '
          'levélben lévő linkre (nézd meg a spam mappát is).')}\n\n'
        : '';
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sikeres regisztráció!'),
        content: Text(
          '${tr('A profilod elmentve, és be vagy jelentkezve.')}\n\n'
          '$verifyText'
          '${trp('Az első {days} nap ingyenes.', {'days': kTrialDays})}\n\n'
          '${tr('Legközelebb az alsó menü Belépés gombjával tudsz belépni az '
          'e-mail címeddel és a jelszavaddal. A profilodat belépve, a '
          'jelszavad megadásával törölheted.')}',
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Rendben'),
          ),
        ],
      ),
    );
  }

  Future<void> _showDeleteCode(String code) {
    var copied = false;
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Sikeres regisztráció!'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('A profilod elmentve.\n\nA SAJÁT TÖRLÉSI KÓDOD:'),
              const SizedBox(height: 10),
              SelectableText(
                code,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Őrizd meg, mert később csak ezzel tudod törölni a profilodat. '
                'Ezt a kódot később nem tudjuk újra megmutatni.',
                style: TextStyle(fontSize: 13),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                setDialogState(() => copied = true);
              },
              child: Text(copied ? 'Kimásolva' : 'Másolás'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Rendben'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openDetail(Expert expert) async {
    unawaited(repo.trackProfileView(expert.id).catchError((_) {}));
    final deleted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: _sheetShape,
      builder: (_) => ExpertDetailSheet(expert: expert, repository: repo),
    );
    if (!mounted) return;
    await _load(silent: true);
    if (deleted == true && mounted) {
      showMessage(context, 'Szakember sikeresen törölve!', color: Colors.red);
    }
  }

  Future<void> _openAdminSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: _sheetShape,
      builder: (_) => AdminRegistrationsSheet(repository: repo),
    );
    if (mounted) await _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    final isAdmin = repo.isAdmin;
    final loggedIn = repo.loggedInExpertId.value != null;

    // Alsó menü: mindig látszik, hogy hol van a belépés és a regisztráció.
    final items = <_NavItem>[
      _NavItem(Icons.groups_outlined, Icons.groups, 'Szakemberek', () {}),
      if (repo.supportsLogin && !loggedIn)
        _NavItem(Icons.login, Icons.login, 'Belépés', _openLogin),
      if (repo.supportsLogin && loggedIn && !isAdmin)
        _NavItem(Icons.person_outline, Icons.person, 'Profilom', _openProfile),
      if (isAdmin)
        _NavItem(
          Icons.admin_panel_settings_outlined,
          Icons.admin_panel_settings,
          'Admin',
          _openAdminSheet,
        ),
      if (!loggedIn)
        _NavItem(
          Icons.person_add_alt_1_outlined,
          Icons.person_add_alt_1,
          'Regisztráció',
          _openRegistration,
        ),
      if (repo.supportsLogin && loggedIn)
        _NavItem(Icons.logout, Icons.logout, 'Kilépés', _signOut),
      _NavItem(Icons.more_horiz, Icons.more_horiz, 'Több', _openMore),
    ];

    return Scaffold(
      backgroundColor: kPageBg,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isAdmin ? Brightness.light : Brightness.dark,
          statusBarBrightness: isAdmin ? Brightness.dark : Brightness.light,
        ),
        child: Column(
          children: [
            _buildHeader(isAdmin),
            _buildMembershipBanner(),
            _buildFilters(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      isAdmin
                          ? 'Szakemberek kezelése (Admin)'
                          : 'Elérhető szakemberek',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        color: isAdmin ? Colors.red.shade800 : Colors.black,
                      ),
                    ),
                  ),
                  Text(
                    proCountText(filtered.length),
                    style: const TextStyle(color: kMuted, fontSize: 14),
                  ),
                ],
              ),
            ),
            Expanded(child: _buildList(filtered)),
          ],
        ),
      ),
      // Billentyűzet nyitásakor (keresés) az alsó menü eltűnik, hogy ne foglaljon helyet.
      bottomNavigationBar: MediaQuery.of(context).viewInsets.bottom > 0
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Divider(height: 1, color: kBorder),
                NavigationBar(
                  height: 72,
                  backgroundColor: Colors.white,
                  surfaceTintColor: Colors.transparent,
                  indicatorColor: kOrangeSoft,
                  selectedIndex: 0,
                  onDestinationSelected: (i) => items[i].onTap(),
                  destinations: [
                    for (final item in items)
                      NavigationDestination(
                        icon: Icon(item.icon),
                        selectedIcon: Icon(item.selectedIcon),
                        label: tr(item.label),
                      ),
                  ],
                ),
              ],
            ),
    );
  }

  /// Narancs fejléc: logó, név, nyelvváltó gomb és egy rövid ismertető.
  Widget _buildHeader(bool isAdmin) {
    final bg = isAdmin ? Colors.red.shade800 : Colors.orange;
    final fg = isAdmin ? Colors.white : kInk;
    return Container(
      width: double.infinity,
      color: bg,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      isAdmin ? 'ADMIN' : 'FM',
                      style: TextStyle(
                        color: isAdmin ? Colors.red.shade800 : Colors.orange,
                        fontWeight: FontWeight.bold,
                        fontSize: isAdmin ? 9 : 18,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isAdmin ? 'FixMester [ADMIN]' : 'FixMester',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.bold,
                        fontSize: 22,
                      ),
                    ),
                  ),
                  if (isAdmin)
                    IconButton(
                      icon: Icon(Icons.list_alt, color: fg),
                      tooltip: 'Regisztráltak megtekintése',
                      onPressed: _openAdminSheet,
                    ),
                  _LanguageButton(color: fg),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Találj megbízható szakembert a kerületedben.',
                style: TextStyle(color: fg, fontSize: 15),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A belépett szakember látja, meddig tart az ingyenes próbaidő, illetve
  /// az előfizetése.
  Widget _buildMembershipBanner() {
    final myId = repo.loggedInExpertId.value;
    if (myId == null) return const SizedBox.shrink();
    final mine = _experts.where((e) => e.id == myId);
    if (mine.isEmpty) return const SizedBox.shrink();
    final me = mine.first;
    final now = DateTime.now();

    String? title;
    var subtitle = '';
    var color = Colors.orange;
    if (me.isPaidAt(now)) {
      title = tr('Aktív előfizetés');
      subtitle = trp('Érvényes eddig: {date}', {
        'date': formatDate(me.paidUntil!),
      });
      color = Colors.green;
    } else {
      final trialEnd = me.trialEnds;
      if (trialEnd != null && now.isBefore(trialEnd)) {
        final days = trialEnd.difference(now).inDays + 1;
        title = trp('Ingyenes próbaidőszak: még {days} nap', {'days': days});
        subtitle = trp('Lejár: {date}', {'date': formatDate(trialEnd)});
        if (kEnforcePayment) {
          subtitle +=
              ' ${trp('Utána havi {fee} Ft a díj.', {'fee': kMonthlyFeeHuf})}';
        }
      } else if (kEnforcePayment) {
        title = tr('Lejárt próbaidő');
        subtitle = trp(
          'A profilod most nem látszik a listában. A havi díj {fee} Ft.',
          {'fee': kMonthlyFeeHuf},
        );
        color = Colors.red;
      }
    }
    if (title == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: color.shade50,
          border: Border.all(color: color.shade200),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(Icons.schedule, color: color.shade900),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: color.shade900,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 13, color: color.shade900),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            onChanged: (val) => setState(() => _query = val),
            decoration: InputDecoration(
              hintText: tr('Keresés név vagy szakma szerint'),
              hintStyle: const TextStyle(color: kMuted),
              prefixIcon: const Icon(Icons.search, color: kMuted),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 16),
              border: _outline(kFieldBorder),
              enabledBorder: _outline(kFieldBorder),
              focusedBorder: _outline(kInk, 1.5),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _filterField(
                  label: 'Szakma',
                  value: _selectedProf,
                  values: [kAllProfessions, ...kProfessions],
                  onChanged: (v) => setState(() => _selectedProf = v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _filterField(
                  label: 'Kerület',
                  value: _selectedDist,
                  values: [kAllDistricts, ...kDistricts],
                  onChanged: (v) => setState(() => _selectedDist = v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  OutlineInputBorder _outline(Color color, [double width = 1]) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  /// Címkés legördülő mező (szakma vagy kerület szűrő).
  Widget _filterField({
    required String label,
    required String value,
    required List<String> values,
    required ValueChanged<String> onChanged,
  }) {
    return InputDecorator(
      isEmpty: false,
      decoration: InputDecoration(
        labelText: tr(label),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.fromLTRB(12, 10, 4, 2),
        border: _outline(kFieldBorder),
        enabledBorder: _outline(kFieldBorder),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          icon: const Icon(Icons.expand_more),
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: Colors.black87,
          ),
          items: [
            for (final v in values)
              DropdownMenuItem<String>(
                value: v,
                child: Text(v, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }

  Widget _buildList(List<Expert> filtered) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => _load(),
                child: const Text('Újrapróbálás'),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: filtered.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    'Nincs a keresésnek megfelelő szakember.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              itemCount: filtered.length + 1 + (_ad == null ? 0 : 1),
              itemBuilder: (context, index) {
                final ad = _ad;
                if (ad != null && index == 0) {
                  return AdCard(key: ValueKey(ad.id), ad: ad, repo: repo);
                }
                final i = ad == null ? index : index - 1;
                if (i == filtered.length) return _buildFooter();
                final item = filtered[i];
                return ExpertCard(
                  expert: item,
                  isMine: item.id == repo.loggedInExpertId.value,
                  onCall: () => callExpert(context, repo, item),
                  onOpen: () => _openDetail(item),
                );
              },
            ),
    );
  }

  /// A lista alján: jogi szövegek és a béta jelzés.
  Widget _buildFooter() {
    const linkStyle = TextStyle(fontSize: 12.5, color: kMuted);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton(
            onPressed: () => openLegalScreen(context),
            child: const Text('ÁSZF', style: linkStyle),
          ),
          const Text('·', style: linkStyle),
          TextButton(
            onPressed: () => openLegalScreen(context, tab: 1),
            child: const Text('Adatvédelem', style: linkStyle),
          ),
          const Text('·', style: linkStyle),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Text('Béta verzió', style: linkStyle),
          ),
        ],
      ),
    );
  }
}

/// Egy elem az alsó menüben.
class _NavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final VoidCallback onTap;

  const _NavItem(this.icon, this.selectedIcon, this.label, this.onTap);
}

/// A fejléc nyelvváltó gombja: földgömb, a nyelv kódja és egy nyíl.
class _LanguageButton extends StatelessWidget {
  final Color color;

  const _LanguageButton({required this.color});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appLang,
      builder: (context, lang, child) => Tooltip(
        message: tr('Nyelv módosítása'),
        child: Material(
          color: Colors.white.withAlpha(77),
          shape: StadiumBorder(side: BorderSide(color: color, width: 1.5)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => showLanguageSheet(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.language, size: 18, color: color),
                  const SizedBox(width: 6),
                  Text(
                    lang.toUpperCase(),
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  Icon(Icons.expand_more, size: 18, color: color),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// --- Szakember kártya ------------------------------------------------------

class ExpertCard extends StatelessWidget {
  final Expert expert;
  final bool isMine;
  final VoidCallback onCall;
  final VoidCallback onOpen;

  const ExpertCard({
    super.key,
    required this.expert,
    this.isMine = false,
    required this.onCall,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final count = expert.reviewCount;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isMine ? Colors.orange : kBorder,
          width: isMine ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExpertAvatar(path: expert.avatar, radius: 28),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              expert.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            expert.dists.isNotEmpty ? expert.dists.first : '',
                            style: const TextStyle(
                              color: kOrangeDeep,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              expert.prof,
                              style: const TextStyle(
                                color: kMuted,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          if (isMine) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: kOrangeSoft,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text(
                                'A te profilod',
                                style: TextStyle(
                                  color: kInk,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_pin,
                            size: 15,
                            color: Colors.red,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              districtsCountText(expert.dists.length),
                              style: const TextStyle(
                                fontSize: 14,
                                color: kMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.star, size: 16, color: Colors.amber),
                          const SizedBox(width: 4),
                          Text(
                            '${tr(expert.ratingText)} ($count)',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onCall,
                    icon: const Icon(Icons.phone, size: 18),
                    label: const Text('Hívás'),
                    style: FilledButton.styleFrom(
                      backgroundColor: kGreen,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(44),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onOpen,
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text('Profil'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kInk,
                      side: const BorderSide(color: kInk, width: 1.5),
                      minimumSize: const Size.fromHeight(44),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// --- Részletes adatlap -----------------------------------------------------

class ExpertDetailSheet extends StatefulWidget {
  final Expert expert;
  final ExpertRepository repository;

  const ExpertDetailSheet({
    super.key,
    required this.expert,
    required this.repository,
  });

  @override
  State<ExpertDetailSheet> createState() => _ExpertDetailSheetState();
}

class _ExpertDetailSheetState extends State<ExpertDetailSheet> {
  late Expert _expert = widget.expert;
  List<Review>? _reviews;
  String? _reviewsError;
  ExpertStats? _stats;
  String? _statsError;

  /// A belépett szakember a saját adatlapját nézi.
  bool get _isOwn => widget.repository.loggedInExpertId.value == _expert.id;

  @override
  void initState() {
    super.initState();
    _loadReviews();
    if (_isOwn) _loadStats();
  }

  Future<void> _loadStats() async {
    try {
      final s = await widget.repository.fetchStats(_expert.id);
      if (!mounted) return;
      setState(() {
        _stats = s;
        _statsError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _statsError = errorText(e));
    }
  }

  void _reloadStats() {
    setState(() {
      _stats = null;
      _statsError = null;
    });
    _loadStats();
  }

  Widget _statTile(IconData icon, String title, int month, int total) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: kOrangeDeep),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 13, color: kMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '$month',
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: kInk,
            ),
          ),
          Text(
            trp('ebben a hónapban · összesen {total}', {'total': total}),
            style: const TextStyle(fontSize: 12, color: kMuted),
          ),
        ],
      ),
    );
  }

  /// Csak a szakember látja a saját adatlapján: mennyien találták meg az appban.
  Widget _statsCard() {
    final stats = _stats;
    final Widget body;
    if (_statsError != null) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${tr('Nem sikerült lekérni a számokat.')} $_statsError',
            style: TextStyle(fontSize: 13, color: Colors.red.shade800),
          ),
          TextButton(onPressed: _reloadStats, child: const Text('Újra')),
        ],
      );
    } else if (stats == null) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
      );
    } else {
      body = Row(
        children: [
          Expanded(
            child: _statTile(
              Icons.visibility_outlined,
              'Profilmegtekintés',
              stats.viewsMonth,
              stats.viewsTotal,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _statTile(
              Icons.phone,
              'Híváskattintás',
              stats.callsMonth,
              stats.callsTotal,
            ),
          ),
        ],
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        border: Border.all(color: const Color(0xFFFFCC80)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bar_chart, size: 20, color: kInk),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Ennyien találtak meg az appban',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: kInk,
                  ),
                ),
              ),
              IconButton(
                onPressed: _reloadStats,
                tooltip: tr('Frissítés'),
                icon: const Icon(Icons.refresh, size: 20, color: kInk),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 8),
          body,
          const SizedBox(height: 10),
          const Text(
            'Egy ember naponta egyszer számít egy megtekintésnek és egyszer egy híváskattintásnak. Azt nem látjuk, hogy a hívás sikerült-e. Ezt a kártyát csak te látod.',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: Color(0xFF5A3A12),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadReviews() async {
    try {
      final list = await widget.repository.fetchReviews(_expert.id);
      if (!mounted) return;
      setState(() {
        _reviews = list;
        _reviewsError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _reviewsError = errorText(e));
    }
  }

  Future<void> _addReview() async {
    final updated = await showDialog<Expert>(
      context: context,
      builder: (_) => AddReviewDialog(
        expertName: _expert.name,
        onSubmit: (review) => widget.repository.addReview(_expert.id, review),
      ),
    );
    if (updated != null && mounted) {
      setState(() => _expert = updated);
      await _loadReviews();
    }
  }

  Future<void> _delete() async {
    final usesPassword = widget.repository.supportsLogin;
    final deleted = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteExpertDialog(
        expertName: _expert.name,
        isAdmin: widget.repository.isAdmin,
        usesPassword: usesPassword,
        onSubmit: (secret) => widget.repository.deleteExpert(
          _expert.id,
          deleteCode: usesPassword ? null : secret,
          password: usesPassword ? secret : null,
        ),
      ),
    );
    if (deleted == true && mounted) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = _expert;
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  ExpertAvatar(path: e.avatar, radius: 35),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.name,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          e.prof,
                          style: const TextStyle(
                            color: Colors.orange,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          trp('Kerületek: {list}', {
                            'list': e.dists.map(tr).join(', '),
                          }),
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(Icons.star, color: Colors.amber, size: 18),
                  const SizedBox(width: 4),
                  Text(
                    e.ratingText,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    ' ${reviewCountText(e.reviewCount)}',
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (_isOwn) ...[_statsCard(), const SizedBox(height: 20)],
              _phoneCard(e),
              const SizedBox(height: 20),
              const Text(
                'Bemutatkozás',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 6),
              Text(
                e.bio,
                style: const TextStyle(color: Colors.black87, fontSize: 14),
              ),
              const SizedBox(height: 20),
              const Text(
                'Munkák képei',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 10),
              _workPhotos(e),
              const SizedBox(height: 24),
              if (widget.repository.canManage(e.id))
                Center(
                  child: OutlinedButton.icon(
                    onPressed: _delete,
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Colors.red,
                      size: 16,
                    ),
                    label: const Text(
                      'Profil törlése',
                      style: TextStyle(color: Colors.red),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.red),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Ügyfelek értékelései',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  OutlinedButton.icon(
                    onPressed: _addReview,
                    icon: const Icon(
                      Icons.rate_review,
                      size: 14,
                      color: Colors.orange,
                    ),
                    label: const Text(
                      'Értékelés',
                      style: TextStyle(fontSize: 12, color: Colors.orange),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: Colors.orange.shade300),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_reviewsError != null)
                Text(
                  _reviewsError!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                )
              else if (_reviews == null)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_reviews!.isEmpty)
                const Text(
                  'Még nincs értékelés.',
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                )
              else
                ..._reviews!.map(_reviewCard),
              const SizedBox(height: 30),
            ],
          ),
        );
      },
    );
  }

  Widget _phoneCard(Expert e) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Telefonszám',
            style: TextStyle(fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  e.phone,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () => callExpert(context, widget.repository, e),
                icon: const Icon(Icons.phone, size: 14),
                label: const Text('Hívás', style: TextStyle(fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _workPhotos(Expert e) {
    if (e.workPhotos.isEmpty) {
      return const Text(
        'Nincsenek feltöltött munkaképek.',
        style: TextStyle(color: Colors.grey, fontSize: 13),
      );
    }
    return SizedBox(
      height: 120,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: e.workPhotos.length,
        itemBuilder: (context, index) {
          // Koppintásra teljes képernyőn megnyílik, nagyítható és lapozható.
          return GestureDetector(
            onTap: () => openPhotoViewer(context, e.workPhotos, index),
            child: Container(
              margin: const EdgeInsets.only(right: 10),
              width: 160,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AppImage(
                  path: e.workPhotos[index],
                  width: 160,
                  height: 120,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _deleteReview(Review rev) async {
    final ok = await confirmDialog(
      context,
      title: 'Értékelés törlése',
      message:
          '${rev.authorName} értékelése véglegesen törlődik. Biztos vagy benne?',
    );
    if (!ok || !mounted) return;
    try {
      final updated = await widget.repository.deleteReview(_expert.id, rev.id);
      if (!mounted) return;
      setState(() => _expert = updated);
      await _loadReviews();
    } catch (e) {
      if (!mounted) return;
      showMessage(context, errorText(e), color: Colors.red.shade700);
    }
  }

  Widget _reviewCard(Review rev) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: Colors.grey.shade100,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    rev.authorName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      rev.date,
                      style: const TextStyle(color: Colors.grey, fontSize: 11),
                    ),
                    if (widget.repository.isAdmin && rev.id.isNotEmpty)
                      IconButton(
                        onPressed: () => _deleteReview(rev),
                        icon: Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: Colors.red.shade700,
                        ),
                        tooltip: 'Értékelés törlése (admin)',
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                StarRow(rating: rev.rating),
                const SizedBox(width: 6),
                Text(
                  '${rev.rating}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              rev.comment,
              style: const TextStyle(fontSize: 13, color: Colors.black87),
            ),
          ],
        ),
      ),
    );
  }
}

// --- Értékelés írása -------------------------------------------------------

class AddReviewDialog extends StatefulWidget {
  final String expertName;
  final Future<Expert> Function(Review review) onSubmit;

  const AddReviewDialog({
    super.key,
    required this.expertName,
    required this.onSubmit,
  });

  @override
  State<AddReviewDialog> createState() => _AddReviewDialogState();
}

class _AddReviewDialogState extends State<AddReviewDialog> {
  final TextEditingController _nameC = TextEditingController();
  final TextEditingController _commentC = TextEditingController();
  int _rating = 5;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameC.dispose();
    _commentC.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameC.text.trim();
    final comment = _commentC.text.trim();
    if (name.isEmpty || comment.isEmpty) {
      setState(() => _error = 'Írd be a neved és a véleményed!');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await widget.onSubmit(
        Review(
          authorName: name,
          comment: comment,
          rating: _rating,
          date: formatToday(),
        ),
      );
      if (!mounted) return;
      Navigator.pop(context, updated);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(trp('Értékelés: {name}', {'name': widget.expertName})),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameC,
              enabled: !_busy,
              maxLength: 40,
              decoration: InputDecoration(labelText: tr('Neved')),
            ),
            const Text(
              'Csillagok:',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            Row(
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 36),
                    icon: Icon(
                      i <= _rating ? Icons.star : Icons.star_border,
                      color: Colors.amber,
                    ),
                    onPressed: _busy ? null : () => setState(() => _rating = i),
                  ),
                Text(
                  '$_rating',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.amber,
                  ),
                ),
              ],
            ),
            TextField(
              controller: _commentC,
              enabled: !_busy,
              maxLines: 3,
              maxLength: 500,
              decoration: InputDecoration(labelText: tr('Vélemény...')),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => openLegalScreen(context),
                child: const Text(
                  'Az értékelésre az ÁSZF szabályai vonatkoznak',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Mégse'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.orange,
            foregroundColor: Colors.white,
          ),
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Küldés'),
        ),
      ],
    );
  }
}

// --- Profil törlése --------------------------------------------------------

class DeleteExpertDialog extends StatefulWidget {
  final String expertName;
  final bool isAdmin;

  /// Igaz: a belépett szakember a jelszavával töröl (Firebase).
  /// Hamis: a regisztrációkor kapott törlési kóddal (helyi demó).
  final bool usesPassword;
  final Future<void> Function(String secret) onSubmit;

  const DeleteExpertDialog({
    super.key,
    required this.expertName,
    required this.isAdmin,
    required this.onSubmit,
    this.usesPassword = false,
  });

  @override
  State<DeleteExpertDialog> createState() => _DeleteExpertDialogState();
}

class _DeleteExpertDialogState extends State<DeleteExpertDialog> {
  final TextEditingController _codeC = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _codeC.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_codeC.text);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(trp('Profil törlése: {name}', {'name': widget.expertName})),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.isAdmin
                ? 'Admin módban kód nélkül is törölheted a profilt.'
                : widget.usesPassword
                ? 'A profilod, a képeid és az értékeléseid véglegesen '
                      'törlődnek. A megerősítéshez add meg a jelszavadat:'
                : 'Add meg a regisztrációkor kapott törlési kódot:',
          ),
          const SizedBox(height: 10),
          if (!widget.isAdmin)
            TextField(
              controller: _codeC,
              enabled: !_busy,
              obscureText: widget.usesPassword,
              autocorrect: !widget.usesPassword,
              textCapitalization: widget.usesPassword
                  ? TextCapitalization.none
                  : TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: tr(
                  widget.usesPassword
                      ? 'Jelszó'
                      : 'Törlési kód (pl. FM-XXXXXXXX)',
                ),
                errorText: _error,
              ),
            )
          else if (_error != null)
            Text(_error!, style: const TextStyle(color: Colors.red)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Mégse'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
          ),
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Törlés'),
        ),
      ],
    );
  }
}

// --- Bejelentkezés (szakembereknek) -----------------------------------------

class LoginDialog extends StatefulWidget {
  final Future<void> Function(String email, String password) onSignIn;
  final Future<void> Function(String email) onResetPassword;

  const LoginDialog({
    super.key,
    required this.onSignIn,
    required this.onResetPassword,
  });

  @override
  State<LoginDialog> createState() => _LoginDialogState();
}

class _LoginDialogState extends State<LoginDialog> {
  final TextEditingController _emailC = TextEditingController();
  final TextEditingController _passC = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _emailC.dispose();
    _passC.dispose();
    super.dispose();
  }

  bool get _emailOk =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_emailC.text.trim());

  Future<void> _signIn() async {
    if (!_emailOk) {
      setState(() {
        _error = 'Add meg a regisztrációkor használt e-mail címet.';
        _info = null;
      });
      return;
    }
    if (_passC.text.isEmpty) {
      setState(() {
        _error = 'Add meg a jelszavadat.';
        _info = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await widget.onSignIn(_emailC.text.trim(), _passC.text);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(e);
      });
    }
  }

  Future<void> _resetPassword() async {
    if (!_emailOk) {
      setState(() {
        _error = 'Írd be fent az e-mail címedet, és utána kérj új jelszót.';
        _info = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await widget.onResetPassword(_emailC.text.trim());
      if (!mounted) return;
      setState(() {
        _busy = false;
        _info =
            'Ha ez az e-mail cím regisztrálva van, elküldtük a jelszó '
            'visszaállító levelet. Nézd meg a spam mappát is.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Szakember belépés'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ügyfelként nem kell belépned. Ez csak a regisztrált '
              'szakembereknek kell, a saját profil kezeléséhez.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _emailC,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: InputDecoration(labelText: tr('E-mail cím')),
            ),
            TextField(
              controller: _passC,
              enabled: !_busy,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              onSubmitted: (_) => _busy ? null : _signIn(),
              decoration: InputDecoration(labelText: tr('Jelszó')),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _busy ? null : _resetPassword,
                child: const Text(
                  'Elfelejtett jelszó',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ),
            if (_error != null)
              Text(
                _error!,
                style: const TextStyle(color: Colors.red, fontSize: 13),
              ),
            if (_info != null)
              Text(
                _info!,
                style: const TextStyle(color: Colors.green, fontSize: 13),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Mégse'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.orange,
            foregroundColor: Colors.white,
          ),
          onPressed: _busy ? null : _signIn,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Belépés'),
        ),
      ],
    );
  }
}

// --- Regisztráció ----------------------------------------------------------

class RegistrationSheet extends StatefulWidget {
  final Future<RegistrationResult> Function(NewExpertData data) onSubmit;

  /// Igaz (Firebase): a szakember jelszót is választ a belépéshez.
  final bool requirePassword;

  const RegistrationSheet({
    super.key,
    required this.onSubmit,
    this.requirePassword = false,
  });

  @override
  State<RegistrationSheet> createState() => _RegistrationSheetState();
}

class _RegistrationSheetState extends State<RegistrationSheet> {
  final TextEditingController _nameC = TextEditingController();
  final TextEditingController _phoneC = TextEditingController();
  final TextEditingController _emailC = TextEditingController();
  final TextEditingController _bioC = TextEditingController();
  final TextEditingController _passC = TextEditingController();
  final TextEditingController _pass2C = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  String _prof = kProfessions.first;
  final Set<String> _selectedDists = {};
  String? _avatarPath;
  final List<String> _workPhotos = [];
  bool _acceptedLegal = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameC.dispose();
    _phoneC.dispose();
    _emailC.dispose();
    _bioC.dispose();
    _passC.dispose();
    _pass2C.dispose();
    super.dispose();
  }

  Future<void> _pickImage({required bool avatar}) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        // A profilkép kicsi (a listában apró körként látszik), így kevesebb
        // adatot kell letölteni, ami olcsóbb a tárhelyen is.
        maxWidth: avatar ? 600 : 1600,
        maxHeight: avatar ? 600 : null,
        imageQuality: avatar ? 80 : 85,
      );
      if (image == null || !mounted) return;
      setState(() {
        if (avatar) {
          _avatarPath = image.path;
        } else {
          _workPhotos.add(image.path);
        }
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error =
            'Nem sikerült megnyitni a galériát. Ellenőrizd az engedélyeket!',
      );
    }
  }

  String? _validate() {
    if (_avatarPath == null) return tr('A profilkép feltöltése kötelező!');
    if (_nameC.text.trim().length < 3) return tr('Add meg a teljes neved!');
    if (_nameC.text.trim().length > 80) {
      return tr('A név legfeljebb 80 karakter lehet!');
    }

    final phone = _phoneC.text.trim();
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (!RegExp(r'^\+?[\d\s/()-]+$').hasMatch(phone) ||
        digits.length < 9 ||
        digits.length > 15) {
      return tr('Érvénytelen telefonszám!');
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_emailC.text.trim())) {
      return tr('Érvénytelen e-mail cím!');
    }
    if (_selectedDists.isEmpty) {
      return tr('Válassz ki legalább egy kerületet!');
    }
    if (widget.requirePassword) {
      if (_passC.text.length < 8) {
        return tr('A jelszó legalább 8 karakter legyen!');
      }
      if (_passC.text != _pass2C.text) {
        return tr('A két jelszó nem egyezik!');
      }
    }
    if (!_acceptedLegal) {
      return tr(
        'A regisztrációhoz el kell fogadnod az ÁSZF-et és az '
        'adatvédelmi tájékoztatót!',
      );
    }
    return null;
  }

  Future<void> _submit() async {
    final problem = _validate();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.onSubmit(
        NewExpertData(
          name: _nameC.text.trim(),
          prof: _prof,
          dists: kDistricts.where(_selectedDists.contains).toList(),
          phone: _phoneC.text.trim(),
          email: _emailC.text.trim(),
          bio: _bioC.text.trim(),
          avatarPath: _avatarPath!,
          workPhotoPaths: List<String>.of(_workPhotos),
          acceptedLegalVersion: kLegalVersion,
          password: widget.requirePassword ? _passC.text : null,
        ),
      );
      if (!mounted) return;
      Navigator.pop(context, result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Új szakember regisztrációja',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: tr('Bezárás'),
                  onPressed: _busy ? null : () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 4),
            _avatarPicker(),
            const SizedBox(height: 12),
            _workPhotoPicker(),
            const SizedBox(height: 8),
            TextField(
              controller: _nameC,
              enabled: !_busy,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: tr('Név')),
            ),
            DropdownButtonFormField<String>(
              value: _prof,
              items: kProfessions
                  .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                  .toList(),
              onChanged: _busy
                  ? null
                  : (val) => setState(() => _prof = val ?? _prof),
              decoration: InputDecoration(
                labelText: tr('Szakma / Szolgáltatás'),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Mely kerületekben vállalsz munkát?',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: Colors.orange,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              height: 220,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(8),
              ),
              child: ListView(
                children: kDistricts.map((dist) {
                  return CheckboxListTile(
                    title: Text(dist, style: const TextStyle(fontSize: 13)),
                    value: _selectedDists.contains(dist),
                    activeColor: Colors.orange,
                    dense: true,
                    onChanged: _busy
                        ? null
                        : (checked) => setState(() {
                            if (checked == true) {
                              _selectedDists.add(dist);
                            } else {
                              _selectedDists.remove(dist);
                            }
                          }),
                  );
                }).toList(),
              ),
            ),
            TextField(
              controller: _phoneC,
              enabled: !_busy,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: tr('Telefonszám')),
            ),
            TextField(
              controller: _emailC,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: tr(
                  widget.requirePassword
                      ? 'E-mail cím (ezzel fogsz belépni)'
                      : 'Valódi E-mail cím',
                ),
              ),
            ),
            if (widget.requirePassword) ...[
              TextField(
                controller: _passC,
                enabled: !_busy,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: tr('Jelszó (legalább 8 karakter)'),
                ),
              ),
              TextField(
                controller: _pass2C,
                enabled: !_busy,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: tr('Jelszó még egyszer'),
                ),
              ),
            ],
            TextField(
              controller: _bioC,
              enabled: !_busy,
              maxLength: 300,
              maxLines: 2,
              decoration: InputDecoration(labelText: tr('Rövid leírás')),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _acceptedLegal,
              activeColor: Colors.orange,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: _busy
                  ? null
                  : (v) => setState(() => _acceptedLegal = v ?? false),
              title: const Text(
                'Elolvastam és elfogadom az ÁSZF-et és az adatvédelmi '
                'tájékoztatót. Tudomásul veszem, hogy a nevem, telefonszámom, '
                'képeim és a profilom adatai az appban nyilvánosan megjelennek.',
                style: TextStyle(fontSize: 12.5),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => openLegalScreen(context),
                icon: const Icon(Icons.description_outlined, size: 16),
                label: const Text(
                  'ÁSZF és adatvédelmi tájékoztató megnyitása',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                ),
              ),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.white,
                ),
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Regisztráció elküldése'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avatarPicker() {
    return Center(
      child: Column(
        children: [
          _avatarPath == null
              ? CircleAvatar(
                  radius: 45,
                  backgroundColor: Colors.orange.shade100,
                  child: const Icon(
                    Icons.person,
                    size: 45,
                    color: Colors.orange,
                  ),
                )
              : ExpertAvatar(path: _avatarPath!, radius: 45),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: _busy ? null : () => _pickImage(avatar: true),
            icon: const Icon(Icons.photo_library, size: 16),
            label: const Text('Profilkép kiválasztása (Galéria)'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _workPhotoPicker() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Munkák képei a galériából:',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: Colors.orange,
            ),
          ),
          const SizedBox(height: 8),
          if (_workPhotos.isEmpty)
            const Text(
              'Még nincs munkakép hozzáadva.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            )
          else
            SizedBox(
              height: 64,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _workPhotos.length,
                itemBuilder: (context, index) {
                  return Stack(
                    children: [
                      Container(
                        margin: const EdgeInsets.only(right: 8, top: 4),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: AppImage(
                            path: _workPhotos[index],
                            width: 60,
                            height: 60,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: GestureDetector(
                          onTap: _busy
                              ? null
                              : () =>
                                    setState(() => _workPhotos.removeAt(index)),
                          child: const CircleAvatar(
                            radius: 9,
                            backgroundColor: Colors.red,
                            child: Icon(
                              Icons.close,
                              size: 12,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: (_busy || _workPhotos.length >= kMaxWorkPhotos)
                ? null
                : () => _pickImage(avatar: false),
            icon: const Icon(
              Icons.add_photo_alternate,
              size: 16,
              color: Colors.orange,
            ),
            label: Text(
              trp('Munkakép hozzáadása ({n}/{max})', {
                'n': _workPhotos.length,
                'max': kMaxWorkPhotos,
              }),
              style: const TextStyle(color: Colors.orange),
            ),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Colors.orange),
            ),
          ),
        ],
      ),
    );
  }
}

// --- Admin lista (csak admin jogosultsággal érhető el) ----------------------

class AdminRegistrationsSheet extends StatefulWidget {
  final ExpertRepository repository;

  const AdminRegistrationsSheet({super.key, required this.repository});

  @override
  State<AdminRegistrationsSheet> createState() =>
      _AdminRegistrationsSheetState();
}

class _AdminRegistrationsSheetState extends State<AdminRegistrationsSheet> {
  List<Expert> _experts = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await widget.repository.fetchExperts();
      if (!mounted) return;
      setState(() {
        _experts = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = errorText(e);
      });
    }
  }

  Future<void> _delete(Expert expert) async {
    final ok = await confirmDialog(
      context,
      title: 'Törlés',
      message:
          '${expert.name} profilja véglegesen törlődik. Biztos vagy benne?',
    );
    if (!ok || !mounted) return;
    try {
      await widget.repository.deleteExpert(expert.id);
      if (!mounted) return;
      setState(() => _error = null);
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      height: MediaQuery.of(context).size.height * 0.75,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Admin: Regisztrációk kezelése',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.red,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Divider(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    itemCount: _experts.length,
                    itemBuilder: (context, index) {
                      final exp = _experts[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        elevation: 1,
                        child: ListTile(
                          leading: ExpertAvatar(path: exp.avatar, radius: 20),
                          title: Text(
                            exp.name,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${exp.prof} | Kerületek: ${exp.dists.join(", ")}\n'
                            'Tel: ${exp.phone}',
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                            icon: const Icon(Icons.delete, color: Colors.red),
                            onPressed: () => _delete(exp),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 6. JOGI SZÖVEGEK (ÁSZF ÉS ADATVÉDELMI TÁJÉKOZTATÓ)
// ---------------------------------------------------------------------------
//
// FIGYELEM: ez általános minta, nem jogi tanács. Éles használat előtt töltsd ki
// a szolgáltatói adatokat (kProvider... konstansok a fájl tetején), és
// ellenőriztesd jogásszal. A díjakra és a fizetésre vonatkozó részeket a fizetés
// bevezetésekor ki kell egészíteni.

const String kProcessors =
    '[ADATFELDOLGOZÓK NEVE, PL. TÁRHELY- ÉS FIZETÉSI SZOLGÁLTATÓ]';

class LegalSection {
  final String title;
  final String body;
  const LegalSection(this.title, this.body);
}

void openLegalScreen(BuildContext context, {int tab = 0}) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => LegalScreen(initialTab: tab)));
}

final List<LegalSection> kTermsSections = [
  const LegalSection(
    'A szolgáltatásról',
    'A FixMester egy online szakember-kereső alkalmazás. Segít az ügyfeleknek '
        'szakembereket (például vízszerelőt, villanyszerelőt, festőt) találni a '
        'saját kerületükben. A szakemberek az appban bemutatkozó adatlapot '
        'hozhatnak létre, az ügyfelek pedig telefonon közvetlenül felvehetik '
        'velük a kapcsolatot.\n\n'
        'A FixMester nem vállalkozó, nem vállal munkát, és nem vesz részt az '
        'ügyfél és a szakember között létrejövő szerződésben. A munka '
        'megrendelése, az árban való megállapodás, a teljesítés és a számlázás '
        'kizárólag az ügyfél és a szakember ügye.',
  ),
  LegalSection(
    'A szolgáltató adatai',
    'Név: $kProviderName\n'
        'Székhely: $kProviderSeat\n'
        'Nyilvántartási szám: $kProviderRegNo\n'
        'Adószám: $kProviderTaxNo\n'
        'E-mail: $kContactEmail',
  ),
  const LegalSection(
    'Ki használhatja az appot',
    'Az app használatához betöltött 18. életév és cselekvőképesség szükséges. '
        'Az ügyfelek regisztráció nélkül kereshetnek szakembert és hívhatják őt. '
        'Szakemberként regisztrációval hozhatsz létre profilt.',
  ),
  const LegalSection(
    'Szakemberek regisztrációja',
    'A regisztrációkor csak valós, pontos adatot adhatsz meg, és csak a saját '
        'nevedben (vagy a vállalkozásod nevében) hozhatsz létre profilt.\n\n'
        'Te felelsz azért, hogy rendelkezel a tevékenységed végzéséhez szükséges '
        'jogosultságokkal (például vállalkozói igazolvány vagy cég, ahol kell: '
        'szakmai képesítés vagy engedély), és hogy a munkádról szabályosan '
        'számlát adsz, és az adókat megfizeted.\n\n'
        'A megadott név, telefonszám, kerületek, bemutatkozás és képek az '
        'appban nyilvánosan megjelennek.\n\n'
        'A profilodat a regisztrációkor kapott törlési kóddal bármikor '
        'törölheted. A kódot őrizd meg: ha elvész, a profil törlését a '
        '$kContactEmail címen kérheted, az adataid ellenőrzése után.',
  ),
  const LegalSection(
    'Tartalmi szabályok',
    'Tilos hamis vagy félrevezető adatot megadni (például nem létező '
        'végzettséget vagy más munkáit saját munkaként feltüntetni), valamint '
        'jogsértő, sértő, gyűlöletkeltő vagy szexuális tartalmat, továbbá '
        'kéretlen reklámot közzétenni.\n\n'
        'Csak olyan képet tölts fel, amelyhez jogod van, és amelyen más személy '
        'vagy ügyfél lakásának felismerhető részletei az ő hozzájárulása nélkül '
        'nem szerepelnek.\n\n'
        'A feltöltött szöveget és képeket a Szolgáltató kizárólag az app '
        'működtetéséhez, a profilod megjelenítéséhez használja fel.\n\n'
        'A szabályokat megszegő profilt vagy tartalmat a Szolgáltató '
        'eltávolíthatja.',
  ),
  LegalSection(
    'Értékelések',
    'Értékelést az írhat, aki ténylegesen igénybe vette a szakember '
        'szolgáltatását, és csak a saját, valós tapasztalatát írhatja le.\n\n'
        'Tilos saját magadat vagy a versenytársadat értékelni, hamis, sértő vagy '
        'jogsértő véleményt írni, értékelésért pedig ellenszolgáltatást adni '
        'vagy kérni.\n\n'
        'A Szolgáltató jelenleg nem ellenőrzi minden egyes értékelés '
        'valódiságát, ezért az értékelések csak tájékoztató jellegűek. A '
        'szabályokat sértő értékelést a Szolgáltató eltávolíthatja. Ha egy '
        'értékelést hamisnak vagy sértőnek tartasz, jelezd a $kContactEmail '
        'címen.',
  ),
  const LegalSection(
    'Felelősség',
    'A szakemberek adatait, képesítését és munkáik minőségét a Szolgáltató nem '
        'ellenőrzi, és a szakember által végzett munkáért, annak hibáiért, '
        'késedelméért vagy az árért nem felel. Az ügyfél és a szakember közötti '
        'szerződésből eredő igényeket (például jótállás, szavatosság, '
        'kártérítés) egymással szemben kell érvényesíteni.\n\n'
        'A Szolgáltató nem garantálja, hogy az app megszakítás és hiba nélkül '
        'működik.\n\n'
        'A Szolgáltató a felelősségét a jogszabályok által megengedett '
        'legnagyobb mértékben kizárja. Ez nem érinti a jogszabály által '
        'kizárhatatlan felelősséget, például a szándékosan okozott kárért, '
        'illetve az emberi élet, testi épség vagy egészség megsértésével okozott '
        'kárért való felelősséget.',
  ),
  const LegalSection(
    'Díjak',
    'Az app használata az ügyfelek számára díjmentes. A szakemberek számára a '
        'szolgáltatás a béta időszak alatt jelenleg díjmentes.\n\n'
        'Ha a Szolgáltató a szakembereknek díjat vezet be (például havi '
        'előfizetést), annak összegéről, a számlázás és a lemondás módjáról a '
        'fizetés előtt egyértelműen tájékoztatást ad, és díjat csak a szakember '
        'kifejezett jóváhagyása után számláz.',
  ),
  const LegalSection(
    'Béta jelleg és módosítások',
    'Az app béta verzió: a funkciók változhatnak, és hibák előfordulhatnak. A '
        'Szolgáltató az appot vagy annak egyes részeit módosíthatja, '
        'szüneteltetheti vagy megszüntetheti.\n\n'
        'Az ÁSZF módosításáról az appban tájékoztatunk, a hatályos változat '
        'verziószáma a szöveg tetején látható. Lényeges módosításnál a '
        'regisztrált szakemberektől újra elfogadást kérünk.',
  ),
  LegalSection(
    'Panaszkezelés, jogviták',
    'Panaszodat a $kContactEmail címen jelezheted, és igyekszünk 30 napon belül '
        'érdemben válaszolni.\n\n'
        'Fogyasztói jogvita esetén a fogyasztó a lakóhelye szerinti békéltető '
        'testülethez is fordulhat.\n\n'
        'Az ÁSZF-re és a szolgáltatásra a magyar jog az irányadó.',
  ),
];

final List<LegalSection> kPrivacySections = [
  LegalSection(
    'Az adatkezelő',
    'Az adatkezelő: $kProviderName (székhely: $kProviderSeat, e-mail: '
        '$kContactEmail).\n\n'
        'Az adatkezelés a természetes személyek személyes adatainak védelméről '
        'szóló (EU) 2016/679 rendelet (GDPR) és az információs önrendelkezési '
        'jogról és az információszabadságról szóló 2011. évi CXII. törvény '
        'szerint történik.',
  ),
  const LegalSection(
    'Milyen adatokat kezelünk',
    'Szakembereknél: név, szakma, kerületek, telefonszám, e-mail cím, '
        'bemutatkozó szöveg, profilkép, munkaképek, valamint az adatlap '
        'megtekintéseinek és a hívás gomb megnyomásainak száma.\n\n'
        'Értékelőknél: az általad megadott név, a csillagos értékelés, a '
        'vélemény szövege és a dátum.\n\n'
        'Az ügyfelek az értékelésen kívül nem adnak meg adatot. Az app nem kér '
        'helyadatot, és nem fér hozzá a névjegyzékedhez. A galériából csak azokat '
        'a képeket olvassa be, amelyeket te választasz ki. A hívás gomb a '
        'telefon tárcsázóját nyitja meg, a hívás tartalmáról az app nem tud.',
  ),
  const LegalSection(
    'Mi jelenik meg nyilvánosan',
    'A szakember neve, szakmája, kerületei, telefonszáma, bemutatkozása, '
        'profilképe és munkaképei, valamint az értékelések (az értékelő neve, '
        'csillagai és szövege) az appot használó bárki számára láthatók. A '
        'szakember e-mail címe nem jelenik meg a profilon.',
  ),
  const LegalSection(
    'Az adatkezelés célja és jogalapja',
    '• Profil létrehozása és megjelenítése az appban: szerződés teljesítése '
        '(GDPR 6. cikk (1) b)), valamint a nyilvános megjelenítéshez adott '
        'hozzájárulásod (6. cikk (1) a)).\n'
        '• Értékelések megjelenítése: hozzájárulásod (6. cikk (1) a)).\n'
        '• Megtekintési és hívási statisztika, az app működtetése és fejlesztése: '
        'a Szolgáltató jogos érdeke (6. cikk (1) f)).\n'
        '• Kapcsolattartás, panaszkezelés: jogos érdek, illetve jogi '
        'kötelezettség.\n\n'
        'A hozzájárulásodat bármikor visszavonhatod, ez nem érinti a '
        'visszavonás előtti adatkezelés jogszerűségét.',
  ),
  const LegalSection(
    'Meddig őrizzük az adatokat',
    'A profil adatait a profil törléséig, az értékeléseket az értékelt '
        'szakember profiljának törléséig vagy az értékelés eltávolításáig '
        'kezeljük. A törlés után az adatokat haladéktalanul töröljük, kivéve, ha '
        'jogszabály (például számviteli szabály) megőrzésre kötelez.',
  ),
  const LegalSection(
    'Kinek adjuk át az adatokat',
    'Az adatokat nem adjuk el, és reklámcélra nem adjuk át. Az app '
        'működtetéséhez adatfeldolgozókat vehetünk igénybe (például tárhely- és '
        'szerverszolgáltatót, e-mail-küldő és fizetési szolgáltatót). '
        'Adatfeldolgozók: $kProcessors\n\n'
        'Ha az adatok az Európai Gazdasági Térségen kívülre kerülnek, erről '
        'külön tájékoztatást adunk.',
  ),
  LegalSection(
    'A te jogaid',
    'Kérheted, hogy tájékoztassunk az adataid kezeléséről, hozzáférhess a '
        'rólad tárolt adatokhoz, kijavítsuk vagy töröljük őket, korlátozzuk a '
        'kezelésüket, kérheted az adataid hordozhatóságát, és tiltakozhatsz a '
        'jogos érdeken alapuló kezelés ellen. Kérésedet a $kContactEmail '
        'címen add le, és legkésőbb egy hónapon belül válaszolunk. A saját '
        'profilodat a törlési kóddal bármikor törölheted az appban.\n\n'
        'Panasz esetén a Nemzeti Adatvédelmi és Információszabadság '
        'Hatósághoz (NAIH, 1055 Budapest, Falk Miksa utca 9-11., naih.hu) '
        'fordulhatsz, vagy bírósághoz is fordulhatsz.',
  ),
  const LegalSection(
    'Adatbiztonság',
    'Az adatok védelme érdekében megfelelő technikai és szervezési '
        'intézkedéseket alkalmazunk. Őrizd meg biztonságban a regisztrációkor '
        'kapott törlési kódot, mert azzal bárki törölheti a profilodat.',
  ),
  const LegalSection(
    'Gyermekek',
    'Az app 18 év felettieknek készült, kiskorúaktól tudatosan nem gyűjtünk '
        'adatot.',
  ),
  LegalSection(
    'Módosítás',
    'Az adatvédelmi tájékoztatót módosíthatjuk. A mindenkor hatályos változat '
        'az appban érhető el, a verzió dátuma: $kLegalVersion.',
  ),
];

class LegalScreen extends StatelessWidget {
  final int initialTab;

  const LegalScreen({super.key, this.initialTab = 0});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.orange,
          foregroundColor: kInk,
          title: const Text('Jogi tudnivalók'),
          bottom: const TabBar(
            indicatorColor: kInk,
            labelColor: kInk,
            unselectedLabelColor: Color(0xB32A1800),
            tabs: [
              Tab(child: Text('ÁSZF')),
              Tab(child: Text('Adatvédelem')),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _LegalPage(
              title: 'Általános Szerződési Feltételek',
              sections: kTermsSections,
            ),
            _LegalPage(
              title: 'Adatvédelmi tájékoztató',
              sections: kPrivacySections,
            ),
          ],
        ),
      ),
    );
  }
}

class _LegalPage extends StatelessWidget {
  final String title;
  final List<LegalSection> sections;

  const _LegalPage({required this.title, required this.sections});

  @override
  Widget build(BuildContext context) {
    final showWarning = kDebugMode && legalPlaceholdersLeft;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (showWarning)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              border: Border.all(color: Colors.red.shade300),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'FEJLESZTŐI FIGYELMEZTETÉS: a szolgáltatói adatok még nincsenek '
              'kitöltve (kProvider... konstansok a main.dart tetején). Éles '
              'kiadás előtt töltsd ki őket! Ez az üzenet csak debug módban '
              'látszik.',
              style: TextStyle(color: Colors.red, fontSize: 12.5),
            ),
          ),
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          trp('Verzió: {version}', {'version': kLegalVersion}),
          style: const TextStyle(color: Colors.grey, fontSize: 12),
        ),
        if (appLang.value != 'hu') ...[
          const SizedBox(height: 8),
          const Text(
            'A jogi szövegek magyar nyelven érvényesek.',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ],
        const SizedBox(height: 16),
        for (var i = 0; i < sections.length; i++) ...[
          Text(
            '${i + 1}. ${sections[i].title}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 6),
          Text(
            sections[i].body,
            style: const TextStyle(fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 18),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 6. TÖBB MENÜ, GYAKORI KÉRDÉSEK, NYELVVÁLASZTÓ
// ---------------------------------------------------------------------------

/// Az ügyfélszolgálat telefonszáma (hívható), és ugyanez olvashatóan.
const String kSupportPhone = '+36301585704';
const String kSupportPhoneDisplay = '+36 30 158 5704';

/// A nyelvválasztó lap. A fejlécből és a Több menüből is ez nyílik meg.
Future<void> showLanguageSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const LanguageSheet(),
  );
}

class LanguageSheet extends StatelessWidget {
  const LanguageSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: kFieldBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Nyelv kiválasztása',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ValueListenableBuilder<String>(
              valueListenable: appLang,
              builder: (context, current, child) => Column(
                children: [
                  for (final language in kLanguages)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _LanguageTile(
                        language: language,
                        selected: language.code == current,
                        onTap: () async {
                          await setLanguage(language.code);
                          if (context.mounted) Navigator.pop(context);
                        },
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'A szakemberek saját szövegei (név, bemutatkozás) azon a nyelven '
              'látszanak, amelyiken megadták. Az ÁSZF és az adatvédelmi '
              'tájékoztató magyarul érvényes.',
              style: TextStyle(fontSize: 13, height: 1.4, color: kMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _LanguageTile extends StatelessWidget {
  final AppLanguage language;
  final bool selected;
  final VoidCallback onTap;

  const _LanguageTile({
    required this.language,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFFFFF3E0) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? Colors.orange : kBorder,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        customBorder: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? Colors.orange : const Color(0xFFEFEDF2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  language.code.toUpperCase(),
                  style: const TextStyle(
                    color: kInk,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  language.name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (selected) const Icon(Icons.check, color: kInk),
            ],
          ),
        ),
      ),
    );
  }
}

/// Narancs kártya a telefonszámmal és egy zöld Hívás gombbal.
class _ContactCard extends StatelessWidget {
  final String title;
  final String? subtitle;

  const _ContactCard({required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        border: Border.all(color: const Color(0xFFFFCC80)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: kInk,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: const TextStyle(fontSize: 14, color: Color(0xFF5A3A12)),
            ),
          ],
          const SizedBox(height: 6),
          const SelectableText(
            kSupportPhoneDisplay,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.3,
              color: kInk,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => dialNumber(context, kSupportPhone),
            icon: const Icon(Icons.phone, size: 18),
            label: const Text('Hívás'),
            style: FilledButton.styleFrom(
              backgroundColor: kGreen,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(44),
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MoreTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? value;
  final VoidCallback onTap;

  const _MoreTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.value,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1DB),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 20, color: kInk),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: const TextStyle(fontSize: 13, color: kMuted),
                    ),
                ],
              ),
            ),
            if (value != null)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text(
                  value!,
                  style: const TextStyle(fontSize: 14, color: kMuted),
                ),
              ),
            const Icon(Icons.chevron_right, color: kMuted),
          ],
        ),
      ),
    );
  }
}

/// "Több" menü: gyakori kérdések, nyelv, jogi szövegek, kapcsolat.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appLang,
      builder: (context, lang, child) {
        final languageName = kLanguages
            .firstWhere((l) => l.code == lang, orElse: () => kLanguages.first)
            .name;
        return Scaffold(
          backgroundColor: kPageBg,
          appBar: AppBar(
            backgroundColor: Colors.orange,
            foregroundColor: kInk,
            title: const Text(
              'Több',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Material(
                color: Colors.white,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: kBorder),
                ),
                child: Column(
                  children: [
                    _MoreTile(
                      icon: Icons.help_outline,
                      title: 'Gyakori kérdések',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const FaqScreen(),
                        ),
                      ),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _MoreTile(
                      icon: Icons.language,
                      title: 'Nyelv',
                      value: languageName,
                      onTap: () => showLanguageSheet(context),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _MoreTile(
                      icon: Icons.description_outlined,
                      title: 'ÁSZF',
                      subtitle: 'Általános szerződési feltételek',
                      onTap: () => openLegalScreen(context),
                    ),
                    const Divider(height: 1, indent: 14, endIndent: 14),
                    _MoreTile(
                      icon: Icons.shield_outlined,
                      title: 'Adatvédelem',
                      subtitle: 'Hogyan kezeljük az adataidat',
                      onTap: () => openLegalScreen(context, tab: 1),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const _ContactCard(
                title: 'Kérdésed van?',
                subtitle: 'Hívj minket, szívesen segítünk.',
              ),
              const SizedBox(height: 20),
              Center(
                child: Text(
                  'FixMester · ${tr('Béta verzió')}',
                  style: const TextStyle(fontSize: 12.5, color: kMuted),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class FaqItem {
  final String question;
  final String answer;
  const FaqItem(this.question, this.answer);
}

/// A gyakori kérdések és válaszok az adott nyelven. A gombok nevei megegyeznek
/// az appban látható felirattal.
List<FaqItem> faqItems(String lang) {
  switch (lang) {
    case 'en':
      return [
        const FaqItem(
          'How do I find a professional?',
          'On the main page, choose the trade and the district, or type a '
              'name into the search box. Use the Call button to phone the '
              'professional right away, or the Profile button to see their '
              'introduction, photos of their work and their reviews.',
        ),
        const FaqItem(
          'Is the app free for customers?',
          'Yes. You do not need to register or log in to search, call or '
              'leave a review, and you do not pay anything.',
        ),
        const FaqItem(
          'How can I review a professional?',
          'Open the professional\'s profile and tap the Rate button. Enter '
              'your name, choose the stars and write your opinion. You can '
              'review each professional once.',
        ),
        FaqItem(
          'How do I register as a professional?',
          'Tap the Sign up button in the bottom menu. Fill in your details '
              '(name, trade, districts, phone number, email address, '
              'password), add a profile photo and accept the Terms and '
              'Conditions. We also send you a confirmation email. The first '
              '$kTrialDays days are free.',
        ),
        const FaqItem(
          'I forgot my password. What can I do?',
          'Tap the Log in button in the bottom menu, enter your email '
              'address and choose Forgot password. We send you an email with '
              'a link where you can set a new password. Check your spam '
              'folder too.',
        ),
        const FaqItem(
          'How can I delete my profile?',
          'Log in, then tap the My profile button in the bottom menu. On your '
              'profile page, the Delete profile button permanently '
              'deletes your profile, your photos and your reviews. You must '
              'enter your password to confirm.',
        ),
      ];
    case 'de':
      return [
        const FaqItem(
          'Wie finde ich eine Fachkraft?',
          'Wähle auf der Startseite den Beruf und den Bezirk, oder gib einen '
              'Namen in die Suche ein. Mit der Schaltfläche Anrufen rufst du '
              'die Fachkraft sofort an. Mit der Schaltfläche Profil siehst du '
              'die Vorstellung, Fotos der Arbeiten und die Bewertungen.',
        ),
        const FaqItem(
          'Ist die App für Kunden kostenlos?',
          'Ja. Zum Suchen, Anrufen und Bewerten musst du dich weder '
              'registrieren noch anmelden, und du zahlst nichts.',
        ),
        const FaqItem(
          'Wie kann ich eine Fachkraft bewerten?',
          'Öffne das Profil der Fachkraft und tippe auf Bewerten. Gib deinen '
              'Namen ein, wähle die Sterne und schreibe deine Meinung. Jede '
              'Fachkraft kannst du einmal bewerten.',
        ),
        FaqItem(
          'Wie registriere ich mich als Fachkraft?',
          'Tippe im unteren Menü auf Registrieren. Gib deine Daten ein '
              '(Name, Beruf, Bezirke, Telefonnummer, E-Mail-Adresse, '
              'Passwort), füge ein Profilbild hinzu und akzeptiere die AGB. '
              'Wir senden dir auch eine Bestätigungs-E-Mail. Die ersten '
              '$kTrialDays Tage sind kostenlos.',
        ),
        const FaqItem(
          'Ich habe mein Passwort vergessen. Was tun?',
          'Tippe im unteren Menü auf Anmelden, gib deine E-Mail-Adresse ein '
              'und wähle Passwort vergessen. Wir senden dir eine E-Mail mit '
              'einem Link, über den du ein neues Passwort festlegst. Schau '
              'auch im Spam-Ordner nach.',
        ),
        const FaqItem(
          'Wie kann ich mein Profil löschen?',
          'Melde dich an und tippe im unteren Menü auf Mein Profil. Auf deiner '
              'Profilseite löscht die Schaltfläche Profil löschen dein Profil, '
              'deine Fotos und deine Bewertungen endgültig. Zur Bestätigung '
              'musst du dein Passwort eingeben.',
        ),
      ];
    default:
      return [
        const FaqItem(
          'Hogyan találok szakembert?',
          'A főoldalon válaszd ki a szakmát és a kerületet, vagy írd be a '
              'nevét a keresőbe. A Hívás gombbal azonnal felhívhatod a '
              'szakembert, a Profil gombbal pedig megnézheted a '
              'bemutatkozását, a munkáinak képeit és az értékeléseit.',
        ),
        const FaqItem(
          'Ingyenes az app az ügyfeleknek?',
          'Igen. A kereséshez, a híváshoz és az értékeléshez nem kell '
              'regisztrálnod vagy belépned, és nem kell fizetned.',
        ),
        const FaqItem(
          'Hogyan értékelhetek egy szakembert?',
          'Nyisd meg a szakember profilját, és nyomd meg az Értékelés '
              'gombot. Add meg a neved, válassz csillagot, és írd meg a '
              'véleményedet. Egy szakembert egyszer értékelhetsz.',
        ),
        FaqItem(
          'Hogyan regisztrálok szakemberként?',
          'Az alsó menüben nyomd meg a Regisztráció gombot. Töltsd ki az '
              'adataidat (név, szakma, kerületek, telefonszám, e-mail cím, '
              'jelszó), tölts fel profilképet, és fogadd el az ÁSZF-et. '
              'Küldünk egy megerősítő e-mailt is. Az első $kTrialDays nap '
              'ingyenes.',
        ),
        const FaqItem(
          'Elfelejtettem a jelszavamat. Mit tegyek?',
          'Az alsó menüben nyomd meg a Belépés gombot, írd be az e-mail '
              'címedet, majd válaszd az Elfelejtett jelszó lehetőséget. '
              'Küldünk egy levelet egy linkkel, amivel új jelszót adhatsz '
              'meg. Nézd meg a spam mappát is.',
        ),
        const FaqItem(
          'Hogyan törölhetem a profilomat?',
          'Lépj be, majd az alsó menüben nyomd meg a Profilom gombot. A '
              'profilod adatlapján a Profil törlése gombbal véglegesen törölheted a '
              'profilodat, a képeidet és az értékeléseidet. A megerősítéshez '
              'meg kell adnod a jelszavadat.',
        ),
      ];
  }
}

class FaqScreen extends StatelessWidget {
  const FaqScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appLang,
      builder: (context, lang, child) {
        final items = faqItems(lang);
        return Scaffold(
          backgroundColor: kPageBg,
          appBar: AppBar(
            backgroundColor: Colors.orange,
            foregroundColor: kInk,
            title: const Text(
              'Gyakori kérdések',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (var i = 0; i < items.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    margin: EdgeInsets.zero,
                    elevation: 0,
                    color: Colors.white,
                    surfaceTintColor: Colors.transparent,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: kBorder),
                    ),
                    child: Theme(
                      data: Theme.of(context)
                          .copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        initiallyExpanded: i == 0,
                        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          14,
                          0,
                          14,
                          14,
                        ),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        iconColor: kInk,
                        collapsedIconColor: kMuted,
                        title: Text(
                          items[i].question,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        children: [
                          Text(
                            items[i].answer,
                            style: const TextStyle(
                              fontSize: 14,
                              height: 1.4,
                              color: Color(0xFF3A352D),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              const _ContactCard(title: 'Nem találtad a választ?'),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// HIRDETÉSI HELY
// ---------------------------------------------------------------------------

/// Azok a hirdetések, amiknek a megtekintését ebben az app-indításban már
/// leszámoltuk (egy hirdetést egy indítás alatt egyszer számolunk).
final Set<String> _adsCounted = {};

/// "Hirdetés" feliratú kártya a lista tetején. Egy dokumentum az `ads`
/// gyűjteményben: imageUrl, linkUrl, title, active, startAt, endAt.
class AdCard extends StatefulWidget {
  final AdBanner ad;
  final ExpertRepository repo;

  const AdCard({super.key, required this.ad, required this.repo});

  @override
  State<AdCard> createState() => _AdCardState();
}

class _AdCardState extends State<AdCard> {
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (_adsCounted.add(widget.ad.id)) {
      unawaited(widget.repo.trackAdView(widget.ad.id).catchError((_) {}));
    }
  }

  Future<void> _open() async {
    final uri = Uri.tryParse(widget.ad.linkUrl);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return;
    unawaited(widget.repo.trackAdClick(widget.ad.id).catchError((_) {}));
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return const SizedBox.shrink();
    final ad = widget.ad;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: kBorder),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: ad.linkUrl.isEmpty ? null : _open,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(12, 8, 12, 6),
                  child: Text(
                    'Hirdetés',
                    style: TextStyle(
                      fontSize: 11.5,
                      letterSpacing: 0.3,
                      color: kMuted,
                    ),
                  ),
                ),
                AspectRatio(
                  aspectRatio: 2,
                  child: Image.network(
                    ad.imageUrl,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stack) {
                      // Ha a kép nem tölthető be, nem mutatunk üres hirdetést.
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) setState(() => _failed = true);
                      });
                      return const SizedBox.shrink();
                    },
                  ),
                ),
                if (ad.title.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                    child: Text(
                      ad.title,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: kInk,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A belépett felhasználó azonosítója. A `ping` akkor is értesíti a figyelőket,
/// ha az érték nem változott (például amikor kiderül, hogy a belépett fiók admin).
class _ExpertIdNotifier extends ValueNotifier<String?> {
  _ExpertIdNotifier() : super(null);

  void ping() => notifyListeners();
}
