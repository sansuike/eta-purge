param(
    [string]$VersionName = "1.9.1",
    [int]$VersionCode = 37,
    [string]$SdkRoot = "",
    [string]$JavaHome = "",
    [string]$Keystore = "",
    [string]$KeystorePass = "android",
    [string]$KeyAlias = "etapurge",
    [switch]$NoLauncher
)

$ErrorActionPreference = "Stop"

$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Libs = Join-Path $Root "libs"
$Work = Join-Path $Root "build-local"
$Dist = Join-Path $Root "dist"

if (-not $SdkRoot) {
    $sdkCandidates = @(@(
        $env:ANDROID_SDK_ROOT,
        (Join-Path $env:LOCALAPPDATA "Android\Sdk"),
        $env:ANDROID_HOME
    ) | Where-Object { $_ -and (Test-Path (Join-Path $_ "platforms")) })
    if ($sdkCandidates.Count -gt 0) {
        $SdkRoot = $sdkCandidates[0]
    }
}
if (-not $SdkRoot -or -not (Test-Path $SdkRoot)) {
    throw "Android SDK not found. Specify -SdkRoot pointing to the SDK directory."
}

$AndroidJar = Join-Path $SdkRoot "platforms\android-35\android.jar"
if (-not (Test-Path $AndroidJar)) {
    $platformDir = Get-ChildItem (Join-Path $SdkRoot "platforms") -Directory | Sort-Object Name -Descending | Select-Object -First 1
    if ($platformDir) { $AndroidJar = Join-Path $platformDir.FullName "android.jar" }
}
if (-not (Test-Path $AndroidJar)) { throw "android.jar not found: $AndroidJar" }

$BuildToolsDir = Get-ChildItem (Join-Path $SdkRoot "build-tools") -Directory | Sort-Object Name -Descending | Select-Object -First 1
if (-not $BuildToolsDir) { throw "Android build-tools not found under $SdkRoot\build-tools" }

$Aapt2 = Join-Path $BuildToolsDir.FullName "aapt2.exe"
$D8Jar = Join-Path $BuildToolsDir.FullName "lib\d8.jar"
$ZipAlign = Join-Path $BuildToolsDir.FullName "zipalign.exe"
$ApkSignerJar = Join-Path $BuildToolsDir.FullName "lib\apksigner.jar"

if (-not $JavaHome) {
    $jdkCandidates = @(@(
        "C:\Program Files\Java\jdk-18.0.2.1",
        "C:\Program Files\Java\jdk-17",
        "C:\Program Files\Java\jdk-21",
        "C:\Program Files\Java\jdk-23",
        $env:JAVA_HOME
    ) | Where-Object { $_ -and (Test-Path (Join-Path $_ "bin\javac.exe")) })
    if ($jdkCandidates.Count -gt 0) {
        $JavaHome = $jdkCandidates[0]
    }
}
if (-not $JavaHome) { throw "JDK 17+ not found. Specify -JavaHome." }

$Java = Join-Path $JavaHome "bin\java.exe"
$Javac = Join-Path $JavaHome "bin\javac.exe"
$Jar = Join-Path $JavaHome "bin\jar.exe"
$Keytool = Join-Path $JavaHome "bin\keytool.exe"

$Suffix = if ($NoLauncher) { "-nolauncher" } else { "" }
foreach ($dir in @("$Work\gen", "$Work\classes", "$Work\dex", "$Work\res", $Dist)) {
    if ($dir -ne $Dist -and (Test-Path $dir)) { Remove-Item -Recurse -Force $dir }
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
}

Write-Host "[1/6] aapt2 compile & link"
& $Aapt2 compile --dir (Join-Path $Root "app\src\main\res") -o (Join-Path $Work "res\compiled.zip")
if ($LASTEXITCODE -ne 0) { throw "aapt2 compile failed" }

$manifestSrc = Get-Content (Join-Path $Root "app\src\main\AndroidManifest.xml") -Raw -Encoding UTF8
if ($NoLauncher) {
    $manifestSrc = [regex]::Replace($manifestSrc, '\s*<category android:name="android\.intent\.category\.LAUNCHER" />', '')
}
$manifestHead = ($manifestSrc -split '<application', 2)[0]
if ($manifestHead -notmatch 'package=') {
    $manifestSrc = $manifestSrc -replace '<manifest xmlns:android="http://schemas\.android\.com/apk/res/android"', '<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="io.github.etapurge"'
}
$manifestDst = Join-Path $Work "AndroidManifest.xml"
[System.IO.File]::WriteAllText($manifestDst, $manifestSrc, (New-Object System.Text.UTF8Encoding($false)))

& $Aapt2 link -o (Join-Path $Work "base.apk") `
    -I $AndroidJar `
    --manifest $manifestDst `
    -A (Join-Path $Root "app\src\main\assets") `
    --java (Join-Path $Work "gen") `
    --min-sdk-version 33 --target-sdk-version 35 `
    --version-code $VersionCode --version-name $VersionName `
    --auto-add-overlay `
    (Join-Path $Work "res\compiled.zip")
if ($LASTEXITCODE -ne 0) { throw "aapt2 link failed" }

Write-Host "[2/6] javac"
$cpItems = @(
    $AndroidJar,
    (Join-Path $Libs "libxposed-api-102.jar"),
    (Join-Path $Libs "libxposed-service-102.jar"),
    (Join-Path $Libs "dexkit-2.3.1.jar"),
    (Join-Path $Libs "kotlin-stdlib-2.0.21.jar"),
    (Join-Path $Libs "flatbuffers-java-23.5.26.jar"),
    (Join-Path $Libs "hiddenapibypass-6.2.jar")
)
$cp = $cpItems -join ";"
$sources = Get-ChildItem (Join-Path $Root "app\src\main\java"), (Join-Path $Work "gen") -Recurse -Filter *.java | ForEach-Object { $_.FullName }
$sourcesFile = Join-Path $Work "sources.txt"
[System.IO.File]::WriteAllLines($sourcesFile, $sources, (New-Object System.Text.UTF8Encoding($false)))

& $Javac -nowarn -encoding UTF-8 --release 17 -classpath $cp -d (Join-Path $Work "classes") "@$sourcesFile"
if ($LASTEXITCODE -ne 0) { throw "javac compile failed" }

Write-Host "[3/6] d8"
$classesJar = Join-Path $Work "classes.jar"
& $Jar cf $classesJar -C (Join-Path $Work "classes") .
if ($LASTEXITCODE -ne 0) { throw "jar packaging failed" }

& $Java -cp $D8Jar com.android.tools.r8.D8 `
    --release --min-api 33 --lib $AndroidJar `
    --classpath (Join-Path $Libs "libxposed-api-102.jar") `
    --output (Join-Path $Work "dex") `
    $classesJar `
    (Join-Path $Libs "libxposed-service-102.jar") `
    (Join-Path $Libs "dexkit-2.3.1.jar") `
    (Join-Path $Libs "kotlin-stdlib-2.0.21.jar") `
    (Join-Path $Libs "flatbuffers-java-23.5.26.jar") `
    (Join-Path $Libs "hiddenapibypass-6.2.jar")
if ($LASTEXITCODE -ne 0) { throw "d8 conversion failed" }

Write-Host "[4/6] package apk"
$unsignedApk = Join-Path $Dist "etapurge-$VersionName$Suffix-unsigned.apk"
$repackJava = Join-Path $Work "RepackApk.java"
$repackSrc = @'
import java.io.*;
import java.util.*;
import java.util.zip.*;

public class RepackApk {
    static class EntryData {
        String name;
        byte[] bytes;
        long time;
        boolean stored;
    }

    static byte[] readAll(InputStream in) throws IOException {
        ByteArrayOutputStream bos = new ByteArrayOutputStream();
        byte[] buf = new byte[65536];
        int n;
        while ((n = in.read(buf)) > 0) bos.write(buf, 0, n);
        return bos.toByteArray();
    }

    static boolean isStored(String name) {
        return name.endsWith(".arsc") || name.endsWith(".so") || name.endsWith(".dex");
    }

    static int priority(String name) {
        if ("resources.arsc".equals(name)) return 0;
        if (isStored(name)) return 1;
        return 2;
    }

    public static void main(String[] args) throws Exception {
        File work = new File(args[0]);
        File root = new File(args[1]);
        File out = new File(args[2]);
        Map<String, EntryData> map = new LinkedHashMap<>();

        try (ZipFile zf = new ZipFile(new File(work, "base.apk"))) {
            Enumeration<? extends ZipEntry> en = zf.entries();
            while (en.hasMoreElements()) {
                ZipEntry ze = en.nextElement();
                if (ze.isDirectory()) continue;
                String norm = ze.getName().replace('\\', '/');
                EntryData d = new EntryData();
                d.name = norm;
                try (InputStream in = zf.getInputStream(ze)) {
                    d.bytes = readAll(in);
                }
                d.time = ze.getTime();
                d.stored = isStored(norm);
                map.put(norm, d);
            }
        }

        File dexDir = new File(work, "dex");
        File[] dexFiles = dexDir.listFiles((dir, name) -> name.endsWith(".dex"));
        if (dexFiles != null) {
            Arrays.sort(dexFiles, Comparator.comparing(File::getName));
            for (File f : dexFiles) {
                addFile(map, f, f.getName(), true);
            }
        }

        File xposedDir = new File(root, "app/src/main/resources/META-INF/xposed");
        for (String name : new String[]{"module.prop", "java_init.list", "scope.list"}) {
            File f = new File(xposedDir, name);
            if (f.isFile()) addFile(map, f, "META-INF/xposed/" + name, false);
        }

        String[][] nativeLibs = {
            {"arm64-v8a", "libdexkit-arm64.so"},
            {"x86_64", "libdexkit-x86_64.so"}
        };
        for (String[] pair : nativeLibs) {
            File f = new File(root, "libs/" + pair[1]);
            if (f.isFile()) addFile(map, f, "lib/" + pair[0] + "/libdexkit.so", true);
        }

        List<EntryData> list = new ArrayList<>(map.values());
        list.sort(Comparator.<EntryData>comparingInt(e -> priority(e.name)).thenComparing(e -> e.name));

        try (ZipOutputStream zos = new ZipOutputStream(new FileOutputStream(out))) {
            for (EntryData d : list) {
                ZipEntry nze = new ZipEntry(d.name);
                if (d.time > 0) nze.setTime(d.time);
                if (d.stored) {
                    nze.setMethod(ZipEntry.STORED);
                    nze.setSize(d.bytes.length);
                    nze.setCompressedSize(d.bytes.length);
                    CRC32 crc = new CRC32();
                    crc.update(d.bytes);
                    nze.setCrc(crc.getValue());
                } else {
                    nze.setMethod(ZipEntry.DEFLATED);
                }
                zos.putNextEntry(nze);
                zos.write(d.bytes);
                zos.closeEntry();
            }
        }
        System.out.println("packaged (normalized + arsc STORED) " + out.getAbsolutePath());
    }

    static void addFile(Map<String, EntryData> map, File f, String arc, boolean stored) throws IOException {
        if (map.containsKey(arc)) return;
        EntryData d = new EntryData();
        d.name = arc;
        try (InputStream in = new FileInputStream(f)) {
            d.bytes = readAll(in);
        }
        d.time = f.lastModified();
        d.stored = stored;
        map.put(arc, d);
    }
}
'@
[System.IO.File]::WriteAllText($repackJava, $repackSrc, (New-Object System.Text.UTF8Encoding($false)))
& $Java $repackJava $Work $Root $unsignedApk
if ($LASTEXITCODE -ne 0) { throw "APK packaging failed" }

Write-Host "[5/6] zipalign & sign"
$alignedApk = Join-Path $Work "aligned.apk"
& $ZipAlign -f -p 4 $unsignedApk $alignedApk
if ($LASTEXITCODE -ne 0) { throw "zipalign failed" }

if (-not $Keystore) {
    $repoKs = Join-Path $Root "signing\etapurge.keystore"
    $Keystore = if (Test-Path $repoKs) { $repoKs } else { Join-Path $Work "etapurge.keystore" }
}
if (-not (Test-Path $Keystore)) {
    & $Keytool -genkeypair -keystore $Keystore -alias $KeyAlias -keyalg RSA -keysize 2048 `
        -validity 10000 -storepass $KeystorePass -keypass $KeystorePass `
        -dname "CN=Eta Purge,O=Local,C=CN" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "keytool failed to generate keystore" }
}

$signedApk = Join-Path $Dist "etapurge-$VersionName$Suffix.apk"
& $Java -jar $ApkSignerJar sign --ks $Keystore --ks-key-alias $KeyAlias `
    --ks-pass "pass:$KeystorePass" --key-pass "pass:$KeystorePass" `
    --out $signedApk $alignedApk
if ($LASTEXITCODE -ne 0) { throw "apksigner sign failed" }

Write-Host "[6/6] verify"
& $Java -jar $ApkSignerJar verify --verbose $signedApk | Select-Object -First 12
if ($LASTEXITCODE -ne 0) { throw "apksigner verify failed" }

python (Join-Path $Root "scripts\check-apk.py") $signedApk
if ($LASTEXITCODE -ne 0) { throw "check-apk.py verification failed" }

Get-Item $signedApk | Select-Object FullName, Length
