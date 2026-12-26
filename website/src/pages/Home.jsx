import { Link } from "react-router-dom";
import PhoneStage from "../components/PhoneStage.jsx";
import ScrollReel from "../components/ScrollReel.jsx";
import downloads from "../data/downloads.json";
import changelog from "../data/changelog.json";

const devices = [
  {
    id: "dm1q",
    name: "Galaxy S23",
    model: "SM-S911B",
    image: "/assets/img/sagarmatha_everest_zone-card.webp",
    alt: "Sagarmatha Everest zone",
    note: "The public Drive folder currently holds a dm1q OTA package.",
  },
  {
    id: "dm2q",
    name: "Galaxy S23+",
    model: "SM-S916B",
    image: "/assets/img/gokyo_lake-card.webp",
    alt: "Gokyo Lake",
    note: "The S23+ folder is published. A public ZIP appears here when it is uploaded.",
  },
  {
    id: "dm3q",
    name: "Galaxy S23 Ultra",
    model: "SM-S918B",
    image: "/assets/img/ama_dablam-card.webp",
    alt: "Ama Dablam",
    note: "The Ultra folder is published. Call screening in this tree is Ultra-only.",
  },
];

const highlights = [
  "Nepal wallpapers and NPL Settings on all three phones.",
  "One UI 9, with each phone built from its own firmware.",
  "A Settings updater that opens the same Drive folder as this site.",
];

export default function Home() {
  const current = downloads.current;
  const publicFile = downloads.devices[0].files[0];
  const latest = changelog.commits.slice(0, 5);

  return (
    <main>
      <section className="hero">
        <div className="wrap hero-grid">
          <div className="hero-copy">
            <h1>NPL ROM, named for Sagarmatha.</h1>
            <p className="lede">
              A custom One UI build for the Galaxy S23, S23+, and S23 Ultra. Maintained by Cosine and
              Nitesh, with Nepal wallpapers, NPL Settings, and the current {current.version} line.
            </p>
            <div className="actions">
              <Link className="btn btn-primary" to="/downloads">
                Get a build
              </Link>
              <Link className="btn btn-ghost" to="/changelog">
                Read the changelog
              </Link>
            </div>
            <p className="hero-meta">
              {current.version} · base {current.base} · {current.platform}
            </p>
          </div>
          <PhoneStage />
        </div>
      </section>

      <section className="section">
        <div className="wrap release-band">
          <div>
            <h2>The public S23 file.</h2>
            <p className="lede">
              Checked {downloads.checked}. The shared folder holds {publicFile.name}, dated{" "}
              {publicFile.date}. S23+ and S23 Ultra folders are published and empty until a matching
              ZIP is uploaded.
            </p>
          </div>
          <div className="actions">
            <a className="btn btn-primary" href={publicFile.url} target="_blank" rel="noopener">
              Download the S23 OTA
            </a>
            <Link className="btn btn-ghost" to="/install">
              Read install notes
            </Link>
          </div>
        </div>
      </section>

      <ScrollReel />

      <section className="section">
        <div className="wrap">
          <div className="section-head">
            <h2>Three phones. One ROM.</h2>
            <p className="muted">Match the ZIP to the model in About phone.</p>
          </div>
          <div className="device-grid">
            {devices.map((device) => (
              <article className="device" key={device.id}>
                <img src={device.image} alt={device.alt} />
                <div className="body">
                  <p className="model">
                    {device.id} · {device.model}
                  </p>
                  <h3>{device.name}</h3>
                  <p className="muted">{device.note}</p>
                  <Link to="/downloads">{device.name} downloads</Link>
                </div>
              </article>
            ))}
          </div>
        </div>
      </section>

      <section className="section band">
        <div className="wrap split">
          <div>
            <h2>What this build is.</h2>
            <p className="lede">
              {changelog.commits.length} NPL branch commits since the Sagarmatha skin are listed on
              the changelog. A published ZIP only includes what was built into that file.
            </p>
            <div className="actions">
              <Link className="btn btn-ghost" to="/features">
                See the features
              </Link>
            </div>
          </div>
          <ul className="plain-list">
            {highlights.map((item) => (
              <li key={item}>{item}</li>
            ))}
          </ul>
        </div>
      </section>

      <section className="section">
        <div className="wrap split">
          <div>
            <h2>The first install wipes the phone.</h2>
            <p className="lede">
              Wipe, then Format Data. A factory reset is not enough. An OTA ZIP updates an existing
              NPL install. It is not a first-install package.
            </p>
            <div className="actions">
              <Link className="btn btn-primary" to="/install">
                Read the install steps
              </Link>
            </div>
          </div>
          <p className="note">
            SM-S911B uses dm1q. SM-S916B uses dm2q. SM-S918B uses dm3q. A file for one phone will not
            install on another.
          </p>
        </div>
      </section>

      <section className="section band">
        <div className="wrap">
          <div className="section-head">
            <h2>Latest commits on the branch.</h2>
            <Link to="/changelog">All {changelog.commits.length} commits</Link>
          </div>
          <div className="timeline">
            {latest.map((commit) => (
              <article className="commit" key={commit.full || commit.hash}>
                <span>{commit.date}</span>
                <a
                  href={`https://github.com/cosinemyan/NPLROM_UN1CA/commit/${encodeURIComponent(commit.full || commit.hash)}`}
                  target="_blank"
                  rel="noopener"
                >
                  <code>{commit.hash}</code>
                </a>
                <span>{commit.subject}</span>
              </article>
            ))}
          </div>
        </div>
      </section>

      <section className="section close">
        <div className="wrap">
          <h2>Get the build for your phone.</h2>
          <p className="lede">
            Downloads stay on the shared Drive folder. Empty folders stay listed until a file is
            uploaded.
          </p>
          <div className="actions">
            <Link className="btn btn-primary" to="/downloads">
              Open downloads
            </Link>
            <a className="btn btn-ghost" href={downloads.shareFolder} target="_blank" rel="noopener">
              Open the shared folder
            </a>
          </div>
        </div>
      </section>
    </main>
  );
}
