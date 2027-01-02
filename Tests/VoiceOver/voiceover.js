// Drives the built app with the Mac's real VoiceOver, through Guidepup, and
// writes down what it says. Meant for a CI runner: it takes over the screen
// reader and the keyboard, and the app must have no saved connection.
// Only made-up example values are ever shown.
const { execFileSync, spawnSync } = require("node:child_process");
const fs = require("node:fs");
const path = require("node:path");
const { voiceOver } = require("@guidepup/guidepup");

const app = path.resolve(process.argv[2] ?? "dist/Ring Stats.app");
const output = path.resolve(process.argv[3] ?? ".build/voiceover");
const transcript = [];
const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

function note(line) {
  console.log(line);
  transcript.push(line);
}

function screenshot(name) {
  spawnSync("/usr/sbin/screencapture", ["-x", path.join(output, `${name}.png`)], { timeout: 10_000 });
}

async function heard(step) {
  const spoken = await voiceOver.lastSpokenPhrase();
  const item = await voiceOver.itemText();
  note(`${step}: "${spoken}" [item: "${item}"]`);
  return `${spoken} ${item}`;
}

/// Moves forward until `wanted` is heard, or `limit` items have gone by.
async function walk(limit, wanted) {
  const all = [];
  for (let step = 1; step <= limit; step++) {
    await voiceOver.next();
    const text = await heard(`  next ${step}`);
    all.push(text);
    if (wanted?.test(text)) return { found: true, all };
  }
  return { found: false, all };
}

function appleScript(...lines) {
  const script = lines.flatMap((line) => ["-e", line]);
  const result = spawnSync("/usr/bin/osascript", script, { encoding: "utf8", timeout: 15_000 });
  return (result.stdout || result.stderr || "").trim();
}

/// The app's open windows, as macOS lists them for assistive technology, and
/// which app and window have the keyboard.
function focusState() {
  const events = 'tell application "System Events" to';
  const windows = appleScript(`${events} get title of windows of process "RingStats"`) || "none";
  const front = appleScript(`${events} get name of first process whose frontmost is true`);
  const focused = appleScript(`${events} get value of attribute "AXFocusedWindow" of process "RingStats"`);
  return `windows: ${windows}; frontmost: ${front}; focused window: ${focused}`;
}

/// Puts the pointer on the app's menu-bar icon and returns where that is.
function pointAtIcon() {
  const script = `
    ObjC.import("CoreGraphics");
    const bars = Application("System Events").processes.byName("RingStats").menuBars;
    const item = bars[bars.length - 1].menuBarItems[0];
    const [x, y] = item.position(), [width, height] = item.size();
    const point = { x: x + width / 2, y: y + height / 2 };
    $.CGEventPost($.kCGHIDEventTap, $.CGEventCreateMouseEvent(null, $.kCGEventMouseMoved, point, 0));
    JSON.stringify(point);`;
  const result = spawnSync("/usr/bin/osascript", ["-l", "JavaScript", "-e", script], { encoding: "utf8", timeout: 15_000 });
  return (result.stdout || result.stderr || "no answer").trim();
}

function click(x, y) {
  const script = `
    ObjC.import("CoreGraphics");
    for (const type of [$.kCGEventMouseMoved, $.kCGEventLeftMouseDown, $.kCGEventLeftMouseUp]) {
      $.CGEventPost($.kCGHIDEventTap, $.CGEventCreateMouseEvent(null, type, { x: ${x}, y: ${y} }, 0));
      delay(0.05);
    }`;
  spawnSync("/usr/bin/osascript", ["-l", "JavaScript", "-e", script], { timeout: 15_000 });
}

const failures = [];
function expect(condition, message) {
  note(`${condition ? "ok" : "FAILED"}: ${message}`);
  if (!condition) failures.push(message);
}

/// The same popover without VoiceOver, to tell the app's behavior from the
/// screen reader's. The coordinates are the runner's 1024-point screen.
async function keyboardWithoutVoiceOver() {
  note("# Keyboard, without VoiceOver");
  const escape = async (name) => {
    await pause(1_500);
    note(`  ${name}: ${focusState()}`);
    screenshot(`0-${name.replaceAll(/\W+/g, "-")}`);
    appleScript('tell application "System Events" to key code 53');
    await pause(1_000);
    const state = focusState();
    note(`  after Escape: ${state}`);
    expect(state.startsWith("windows: none"), `Escape closes the popover (${name})`);
    if (!state.startsWith("windows: none")) click(200, 560);
    await pause(1_000);
  };
  execFileSync("/usr/bin/open", [app]);
  await pause(4_000);
  click(369, 516);
  await escape("opened by See an Example");
  click(784, 15);
  await escape("opened by the icon");
  spawnSync("/usr/bin/pkill", ["-x", "RingStats"]);
  await pause(1_500);
}

async function main() {
  fs.mkdirSync(output, { recursive: true });
  await keyboardWithoutVoiceOver();
  await voiceOver.start({ capture: true });
  // Opening it brings it to the front. Guidepup's own activate command sends
  // the app an Apple event, which macOS asks a person to allow.
  execFileSync("/usr/bin/open", [app]);
  await pause(5_000);

  note("# Setup window");
  screenshot("1-setup-window");
  // VoiceOver starts on the control with the keyboard focus, inside the
  // window's scroll area. Never interact with a control: that reads its
  // letters, and ends in "content is empty".
  await voiceOver.perform(voiceOver.keyboardCommands.describeItem);
  await heard("  start");
  const setup = await walk(8, /See an Example/i);
  expect(setup.found, "VoiceOver reaches See an Example in the setup window");
  if (setup.found) {
    await voiceOver.act();
    await pause(2_000);
    note("# Popover with the example");
    note(`  ${focusState()}`);
    screenshot("2-example");
    await heard("  after VO-Space");
    const strip = await walk(4, /Stats.*scroll area/i);
    expect(strip.found, "the stats' scroll area has a name");
    await voiceOver.interact();
    const first = await heard("  interact");
    const stats = await walk(4);
    expect(/Readiness, \d+/.test([first, ...stats.all].join("\n")), "VoiceOver reads a score in words");
    await voiceOver.stopInteracting();
    await heard("  stop interacting");
  }

  // VoiceOver's own keys include Control, which used to open the menu here.
  note("# Menu-bar icon");
  note(`  ${focusState()}`);
  click(200, 500);
  await pause(1_000);
  note(`  after a click outside: ${focusState()}`);
  // On a runner, VoiceOver's own commands for the status menus stop at an
  // empty "Status Menus" place, so bring its cursor to the icon by pointer.
  await voiceOver.perform(voiceOver.commanderCommands.TOGGLE_VOICEOVER_CURSOR_FOLLOWS_MOUSE_ON_OR_OFF);
  await heard("  follow the pointer");
  note(`  pointer: ${pointAtIcon()}`);
  await pause(1_500);
  await voiceOver.perform(voiceOver.commanderCommands.DESCRIBE_ITEM_IN_MOUSE_POINTER);
  screenshot("3-on-icon");
  const onIcon = /Ring Stats/i.test(await heard("  arrived"));
  expect(onIcon, "VoiceOver finds the menu-bar icon");
  if (onIcon) {
    // The real keys: Guidepup's act() presses without Control and Option.
    await voiceOver.perform(voiceOver.keyboardCommands.performDefaultActionForItem);
    await pause(1_500);
    screenshot("4-icon-pressed");
    note(`  after VO-Space: ${focusState()}`);
    await heard("  after VO-Space");
    const opened = await walk(4);
    expect(/Stats.*scroll area|Example values/i.test(opened.all.join("\n")), "VO-Space on the icon opens the popover, not the menu");
  }
}

main()
  .catch((error) => {
    note(`ERROR: ${error.stack}\n${error.cause?.stack ?? ""}`);
    failures.push(error.message);
    screenshot("error");
  })
  .finally(async () => {
    await voiceOver.stop().catch(() => {});
    spawnSync("/usr/bin/pkill", ["-x", "RingStats"]);
    fs.writeFileSync(path.join(output, "transcript.txt"), transcript.join("\n") + "\n");
    process.exit(failures.length ? 1 : 0);
  });
