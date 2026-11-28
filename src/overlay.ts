import { closeMainWindow, environment, getPreferenceValues, showHUD } from "@raycast/api";
import { execFileSync, spawn } from "child_process";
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
}

const BINARY = "keyglance-overlay";
const pidFile = path.join(environment.supportPath, "overlay.pid");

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

/** Show the overlay, or fade it out if it's already visible. */
export async function toggleOverlay() {
  await closeMainWindow({ clearRootSearch: true });

  const existing = runningOverlay();
  if (existing) {
    process.kill(existing, "SIGTERM");
    fs.rmSync(pidFile, { force: true });
    return;
  }

  const binary = path.join(environment.assetsPath, BINARY);
  if (!fs.existsSync(binary)) {
    await showHUD("Keyglance helper missing — run `npm run build:swift`");
    return;
  }
  fs.chmodSync(binary, 0o755);

  const prefs = getPreferenceValues<Prefs>();
  const config = {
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
    practice: prefs.practicePad,
  };

  const child = spawn(binary, ["--config", JSON.stringify(config)], { detached: true, stdio: "ignore" });
  child.unref();

  if (child.pid) {
    fs.mkdirSync(environment.supportPath, { recursive: true });
    fs.writeFileSync(pidFile, String(child.pid));
  }
}
