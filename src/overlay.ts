import { closeMainWindow, environment, getPreferenceValues, showHUD } from "@raycast/api";
import { execFileSync } from "child_process";
import fs from "fs";
import path from "path";

interface Prefs {
  dismiss: "fade" | "toggle";
  delay: string;
  theme: string;
  position: "center" | "bottom" | "top";
  size: "small" | "medium" | "large";
  opacity: string;
  modifiers: "live" | "corners" | "off";
  physical: "auto" | "ansi" | "iso";
  ghost: boolean;
  fingers: boolean;
  homeRow: boolean;
  clickThrough: boolean;
  practicePad: boolean;
  keepWarm?: string;
}

const BINARY = "keyglance-overlay";
const pidFile = path.join(environment.supportPath, "overlay.pid");
const stateFile = path.join(environment.supportPath, "state.json");
const requestFile = path.join(environment.supportPath, "request.json");

/**
 * The Typing switch position saved by the overlay. It wins over the Typing Pad setting until that
 * setting is changed in Raycast (the saved `pref` no longer matches), then the setting takes over.
 */
function rememberedPad(pref: boolean): boolean {
  try {
    const saved = JSON.parse(fs.readFileSync(stateFile, "utf8")) as { practice?: unknown; pref?: unknown };
    if (typeof saved.practice === "boolean" && saved.pref === pref) return saved.practice;
  } catch {
    // No saved state yet.
  }
  return pref;
}

/** True when `pid` is alive *and* is our overlay (guards against PID reuse). */
function isOverlay(pid: number): boolean {
  try {
    process.kill(pid, 0);
    const comm = execFileSync("/bin/ps", ["-p", String(pid), "-o", "comm="]).toString();
    return comm.includes(BINARY);
  } catch {
    return false;
  }
}

function runningOverlay(): number | undefined {
  try {
    const pid = Number(fs.readFileSync(pidFile, "utf8").trim().split(" ")[0]);
    return pid > 0 && isOverlay(pid) ? pid : undefined;
  } catch {
    return undefined;
  }
}

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

const APP_PLIST = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>${BINARY}</string>
  <key>CFBundleIdentifier</key><string>com.keyglance.overlay</string>
  <key>CFBundleName</key><string>Keyglance</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
`;

/**
 * Wrap the helper in a tiny .app inside the support folder and launch it through LaunchServices.
 *
 * - Raycast kills processes a command spawned once the command finishes, so the helper must not be
 *   our child process; `open` makes launchd its parent.
 * - Raycast rewrites `assets/` in place on rebuilds and macOS kills binaries modified in place
 *   ("Code Signature Invalid"), so the bundle is rebuilt from a fresh copy whenever the asset changes.
 */
function appPaths() {
  const app = path.join(environment.supportPath, "Keyglance.app");
  return { app, exe: path.join(app, "Contents", "MacOS", BINARY), stamp: path.join(app, "Contents", "source-stamp") };
}

/**
 * Fingerprint of the bundled helper. Recorded inside the .app when it's built, because the copied
 * binary itself changes when it's signed, so comparing the two files directly would always differ.
 */
function assetStamp(asset: string): string {
  const st = fs.statSync(asset);
  return `${st.size}-${Math.round(st.mtimeMs)}`;
}

function appIsCurrent(asset: string): boolean {
  const { exe, stamp } = appPaths();
  try {
    return fs.existsSync(exe) && fs.readFileSync(stamp, "utf8") === assetStamp(asset);
  } catch {
    return false;
  }
}

function buildApp(asset: string) {
  const { app, exe, stamp } = appPaths();
  fs.rmSync(app, { recursive: true, force: true });
  fs.mkdirSync(path.dirname(exe), { recursive: true });
  fs.writeFileSync(path.join(app, "Contents", "Info.plist"), APP_PLIST);
  fs.copyFileSync(asset, exe);
  fs.chmodSync(exe, 0o755);
  try {
    execFileSync("/usr/bin/codesign", ["--force", "--sign", "-", app], { stdio: "ignore" });
  } catch {
    // The linker's ad-hoc signature is usually enough for a locally built app.
  }
  fs.writeFileSync(stamp, assetStamp(asset)); // written last: a half-built app never looks current
}

/** Stop a helper immediately and wait until it's really gone (so it can't touch the new one's files). */
async function stopHelper(pid: number) {
  try {
    process.kill(pid, "SIGKILL");
  } catch {
    return;
  }
  for (let i = 0; i < 50; i++) {
    try {
      process.kill(pid, 0);
    } catch {
      return;
    }
    await sleep(10);
  }
}

function buildConfig() {
  const prefs = getPreferenceValues<Prefs>();
  return {
    dismiss: prefs.dismiss,
    delay: Number(prefs.delay),
    theme: prefs.theme,
    position: prefs.position,
    size: prefs.size,
    opacity: Number(prefs.opacity),
    modifiers: prefs.modifiers,
    physical: prefs.physical,
    ghost: prefs.ghost,
    fingers: prefs.fingers,
    homeRow: prefs.homeRow,
    clickThrough: prefs.clickThrough,
    practice: rememberedPad(prefs.practicePad),
    padPref: prefs.practicePad,
    keepWarm: Number(prefs.keepWarm ?? "60"),
  };
}

/**
 * Show the overlay, or fade it out if it's already visible.
 *
 * Fast path: after hiding, the helper stays running (idle, no timers) for the Keep Ready period, so
 * a press only writes the latest settings and sends SIGUSR2 — no process launch at all.
 */
export async function toggleOverlay() {
  await closeMainWindow({ clearRootSearch: true });

  const asset = path.join(environment.assetsPath, BINARY);
  if (!fs.existsSync(asset)) {
    await showHUD("Keyglance helper missing — run `npm run build:swift`");
    return;
  }
  const config = buildConfig();
  const existing = runningOverlay();
  const current = appIsCurrent(asset);

  // Warm path: the helper is loaded and up to date, so just hand it the press.
  if (existing && current) {
    fs.writeFileSync(requestFile, JSON.stringify(config));
    process.kill(existing, "SIGUSR2");
    return;
  }

  // A newer helper was installed: stop the old one before replacing its app.
  if (existing) await stopHelper(existing);
  if (!current) buildApp(asset);
  const { app } = appPaths();
  fs.writeFileSync(requestFile, JSON.stringify(config));

  // Don't clear the pid file here: a launch from a press a moment ago may have just written it.
  // The helper's single-instance lock decides who runs; extra copies hand their press over and quit.
  try {
    // -n: always a fresh instance, -g: don't steal focus (the typing pad focuses itself).
    execFileSync("/usr/bin/open", [
      "-n",
      "-g",
      app,
      "--args",
      "--config",
      JSON.stringify(config),
      "--pid-file",
      pidFile,
      "--state-file",
      stateFile,
      "--request-file",
      requestFile,
    ]);
  } catch (err) {
    await showHUD(`Keyglance couldn't start: ${(err as Error).message}`);
    return;
  }

  // The helper writes its own PID; if it never shows up, tell the user instead of silently doing nothing.
  for (let i = 0; i < 80; i++) {
    await sleep(25);
    if (runningOverlay()) return;
  }
  fs.rmSync(appPaths().stamp, { force: true }); // rebuild the app on the next press
  await showHUD("Keyglance couldn't start — try again");
}
