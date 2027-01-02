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

const failures = [];
function expect(condition, message) {
  note(`${condition ? "ok" : "FAILED"}: ${message}`);
  if (!condition) failures.push(message);
}

async function main() {
  fs.mkdirSync(output, { recursive: true });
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
  await voiceOver.press("Escape");
  await pause(500);
  const { moveToMenuBar, moveToFirstStatusMenuInMenuBar } = voiceOver.keyboardCommands;
  const routes = {
    "VO-M twice, slowly": async () => {
      await voiceOver.perform(moveToMenuBar);
      await heard("  first VO-M");
      await voiceOver.perform(moveToMenuBar);
    },
    "VO-M-M": () => voiceOver.perform(moveToFirstStatusMenuInMenuBar),
    "the status menus command": () => voiceOver.perform(voiceOver.commanderCommands.GO_TO_STATUS_MENUS),
  };
  let onIcon = false;
  for (const [name, go] of Object.entries(routes)) {
    note(`  route: ${name}`);
    execFileSync("/usr/bin/open", [app]);
    await pause(1_500);
    await go();
    screenshot(`3-${name.replaceAll(/\W+/g, "-")}`);
    onIcon = /Ring Stats/i.test(await heard("  arrived"));
    if (!onIcon) onIcon = (await walk(3, /Ring Stats/i)).found;
    if (onIcon) break;
  }
  expect(onIcon, "VoiceOver finds the menu-bar icon");
  if (onIcon) {
    await voiceOver.act();
    await pause(1_500);
    screenshot("4-icon-pressed");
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
