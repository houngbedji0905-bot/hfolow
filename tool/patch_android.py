"""Prépare le projet Android généré par « flutter create » pour Google Play.

- identifiant Google Play : com.hfolow.app (définitif)
- compileSdk / targetSdk 36 (exigence Google Play depuis le 31 août 2026), minSdk 24
- Java 17 et désugarage (exigés par flutter_local_notifications 21+)
- Android Gradle Plugin >= 8.11.1, Gradle >= 8.14.3
- signature de publication si android/key.properties existe, sinon clé de test
Le script peut être relancé sans risque."""
import pathlib
import re
import sys

APP_ID = "com.hfolow.app"
AGP_MIN = (8, 11, 1)
GRADLE_MIN = (8, 14, 3)
KOTLIN_MIN = (2, 3, 0)


def version(txt):
    return tuple(int(x) for x in re.findall(r"\d+", txt)[:3])


def au_moins(match_version, minimum):
    v = version(match_version)
    v = v + (0,) * (3 - len(v))
    return v if v >= minimum else minimum


def texte_version(v):
    return ".".join(str(x) for x in v)


app = pathlib.Path("android/app")
kts = app / "build.gradle.kts"
groovy = app / "build.gradle"

if kts.exists():
    f, s, est_kts = kts, kts.read_text(), True
elif groovy.exists():
    f, s, est_kts = groovy, groovy.read_text(), False
else:
    sys.exit("android/app/build.gradle(.kts) introuvable : lancez d'abord « flutter create ».")

eq = " = " if est_kts else " = "

# SDK et identifiant
s = re.sub(r"compileSdk(Version)?\s*=?\s*[\w.]+", "compileSdk = 36", s, count=1)
s = re.sub(r"targetSdk(Version)?\s*=?\s*[\w.]+", "targetSdk = 36", s, count=1)
s = re.sub(r"minSdk(Version)?\s*=?\s*[\w.]+", "minSdk = 24", s, count=1)
s = re.sub(r'applicationId\s*=?\s*"[^"]+"', f'applicationId = "{APP_ID}"', s, count=1)

# Java 17
s = re.sub(r"JavaVersion\.VERSION_(1_8|11)", "JavaVersion.VERSION_17", s)
s = re.sub(r"jvmTarget\s*=\s*['\"](1\.8|11)['\"]", "jvmTarget = '17'" if not est_kts else 'jvmTarget = "17"', s)

# Kotlin 2.3+ : « kotlinOptions.jvmTarget » est refusé, on passe au bloc compilerOptions
if re.search(r"kotlinOptions\s*\{", s):
    s = re.sub(r"\n[ \t]*kotlinOptions\s*\{[^}]*\}[ \t]*\n", "\n", s, count=1)
    if est_kts:
        s += ("\nkotlin {\n    compilerOptions {\n"
              "        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)\n    }\n}\n")
    else:
        s += ("\nkotlin {\n    compilerOptions {\n"
              "        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17\n    }\n}\n")

# Désugarage
if est_kts:
    if "isCoreLibraryDesugaringEnabled" not in s:
        s = s.replace("compileOptions {", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
    if "desugar_jdk_libs" not in s:
        s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
else:
    if "coreLibraryDesugaringEnabled" not in s:
        s = s.replace("compileOptions {", "compileOptions {\n        coreLibraryDesugaringEnabled true", 1)
    if "desugar_jdk_libs" not in s:
        s += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"

# Signature de publication
if "key.properties" not in s:
    if est_kts:
        entete = (
            "val keystoreProperties = Properties()\n"
            'val keystorePropertiesFile = rootProject.file("key.properties")\n'
            "if (keystorePropertiesFile.exists()) {\n"
            "    keystoreProperties.load(FileInputStream(keystorePropertiesFile))\n"
            "}\n\n"
        )
        bloc = (
            "    signingConfigs {\n"
            '        create("release") {\n'
            "            if (keystorePropertiesFile.exists()) {\n"
            '                keyAlias = keystoreProperties["keyAlias"] as String\n'
            '                keyPassword = keystoreProperties["keyPassword"] as String\n'
            '                storeFile = file(keystoreProperties["storeFile"] as String)\n'
            '                storePassword = keystoreProperties["storePassword"] as String\n'
            "            }\n"
            "        }\n"
            "    }\n\n"
            "    buildTypes {"
        )
        choix = ('signingConfig = if (keystorePropertiesFile.exists()) signingConfigs.getByName("release") '
                 'else signingConfigs.getByName("debug")')
        s = re.sub(r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)', choix, s, count=1)
    else:
        entete = (
            "def keystoreProperties = new Properties()\n"
            "def keystorePropertiesFile = rootProject.file('key.properties')\n"
            "if (keystorePropertiesFile.exists()) {\n"
            "    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))\n"
            "}\n\n"
        )
        bloc = (
            "    signingConfigs {\n"
            "        release {\n"
            "            if (keystorePropertiesFile.exists()) {\n"
            "                keyAlias keystoreProperties['keyAlias']\n"
            "                keyPassword keystoreProperties['keyPassword']\n"
            "                storeFile file(keystoreProperties['storeFile'])\n"
            "                storePassword keystoreProperties['storePassword']\n"
            "            }\n"
            "        }\n"
            "    }\n\n"
            "    buildTypes {"
        )
        choix = "signingConfig keystorePropertiesFile.exists() ? signingConfigs.release : signingConfigs.debug"
        s = re.sub(r"signingConfig\s*=?\s*signingConfigs\.debug", choix, s, count=1)
    s = s.replace("android {", entete + "android {", 1)
    s = s.replace("    buildTypes {", bloc, 1)
    if est_kts:
        # « java » désigne l'extension Gradle dans un script .kts : il faut importer les classes.
        s = "import java.io.FileInputStream\nimport java.util.Properties\n\n" + s

f.write_text(s)
print("Corrigé :", f)

# Versions des outils (seulement vers le haut)
for reglages in (pathlib.Path("android/settings.gradle.kts"), pathlib.Path("android/settings.gradle")):
    if not reglages.exists():
        continue
    t = reglages.read_text()
    t = re.sub(r'(com\.android\.application"\)?\s*version\s*\(?")([\d.]+)',
               lambda m: m.group(1) + texte_version(au_moins(m.group(2), AGP_MIN)), t)
    t = re.sub(r'(org\.jetbrains\.kotlin\.android"\)?\s*version\s*\(?")([\d.]+)',
               lambda m: m.group(1) + texte_version(au_moins(m.group(2), KOTLIN_MIN)), t)
    reglages.write_text(t)
    print("Corrigé :", reglages)

wrapper = pathlib.Path("android/gradle/wrapper/gradle-wrapper.properties")
if wrapper.exists():
    t = wrapper.read_text()
    t = re.sub(r"gradle-([\d.]+)-(all|bin)\.zip",
               lambda m: f"gradle-{texte_version(au_moins(m.group(1), GRADLE_MIN))}-{m.group(2)}.zip", t)
    wrapper.write_text(t)
    print("Corrigé :", wrapper)
