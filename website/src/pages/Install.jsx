import { Link } from "react-router-dom";
import downloads from "../data/downloads.json";

const steps = [
  {
    title: "Match the phone",
    body: "SM-S911B uses the dm1q package. SM-S916B uses dm2q. SM-S918B uses dm3q. Check the model in About phone before you download.",
  },
  {
    title: "Unlocked bootloader",
    body: "The bootloader must be unlocked, and a custom recovery such as OrangeFox is required for the ZIP and OTA path.",
  },
  {
    title: "First install",
    body: "Wipe, then Format Data. A factory reset or Advanced Wipe is not enough for the first install. This erases the phone.",
  },
  {
    title: "Patched vbmeta",
    body: "The S23, S23+, and S23 Ultra packages include that phone’s patched vbmeta and flash it during install. Use the patched image from the package, not a vbmeta disabler.",
  },
  {
    title: "Check the file",
    body: "If the downloads page lists a SHA-256, compare it with the ZIP before you flash. A package built with the integrity check also verifies itself in recovery and stops before writing partitions when the check fails.",
  },
  {
    title: "Flash the ZIP",
    body: "Install the matching flashable ZIP from recovery. After the first boot, later updates can use the Settings OTA screen with a signed package for the same device.",
  },
  {
    title: "OTA packages",
    body: "An OTA ZIP updates an existing NPL install. It is not a first-install package. The updater rejects a package built for a different device.",
  },
];

export default function Install() {
  return (
    <main className="section">
      <div className="wrap">
        <h1>Install</h1>
        <p className="lede">
          NPL ROM is a custom firmware. Use only the package for your model, and keep a backup. The
          first install wipes the phone.
        </p>
        <ol className="steps">
          {steps.map((step) => (
            <li key={step.title}>
              <h2>{step.title}</h2>
              <p>{step.body}</p>
            </li>
          ))}
        </ol>
        {downloads.devices.some((device) => device.files.some((file) => file.sha256)) ? (
          <div className="release-notes">
            <h2>Published SHA-256</h2>
            {downloads.devices.flatMap((device) =>
              device.files
                .filter((file) => file.sha256)
                .map((file) => (
                  <p className="sha" key={file.name}>
                    {file.name}
                    <br />
                    <code>{file.sha256}</code>
                  </p>
                )),
            )}
          </div>
        ) : null}
        <p className="note">
          Bootloader bit and modem must be compatible with the firmware the ZIP was built from. If a
          build fails to boot, stop and check the install notes for that build before flashing again.
        </p>
        <p className="follow">
          <Link to="/downloads">Back to downloads</Link>
        </p>
      </div>
    </main>
  );
}
