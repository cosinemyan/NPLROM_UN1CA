import { Link } from "react-router-dom";
import downloads from "../data/downloads.json";

export default function Downloads() {
  return (
    <main className="section">
      <div className="wrap">
        <h1>Downloads</h1>
        <p className="lede">
          Builds are shared from the same Google Drive folder the Settings updater opens. Match the
          ZIP to your exact model. A file for the S23 will not install on the S23+ or the Ultra.
        </p>
        <p className="note">
          Public folder checked {downloads.checked}. Empty device folders stay listed until a build
          is uploaded.
        </p>
        <div className="actions">
          <a className="btn btn-primary" href={downloads.shareFolder} target="_blank" rel="noopener">
            Open the shared folder
          </a>
          <a className="btn btn-ghost" href={downloads.source} target="_blank" rel="noopener">
            Source on GitHub
          </a>
        </div>

        <div className="download-list">
          {downloads.devices.map((device) => (
            <article className="download" key={device.id}>
              <p className="model">
                {device.id} · {device.model}
              </p>
              <h2>{device.name}</h2>
              {device.files.length ? (
                device.files.map((file) => (
                  <div className="release" key={file.url}>
                    <p className="model">
                      {file.kind} · {file.date}
                    </p>
                    <h3>{file.name}</h3>
                    {file.sha256 ? (
                      <p className="sha">
                        SHA-256 <code>{file.sha256}</code>
                      </p>
                    ) : (
                      <p className="muted">No SHA-256 is published for this file yet.</p>
                    )}
                    <a className="btn btn-primary" href={file.url} target="_blank" rel="noopener">
                      Download
                    </a>
                  </div>
                ))
              ) : (
                <p className="muted">No public file is in this folder yet.</p>
              )}
              <p>
                <a href={device.folder} target="_blank" rel="noopener">
                  Open {device.name} folder
                </a>
              </p>
            </article>
          ))}
        </div>

        <p className="muted follow">
          GitHub has no release builds. The public S23 file right now is the 22 December 2026 OTA.
          S23+ and S23 Ultra folders are published and stay empty until a matching ZIP is uploaded.
          An OTA updates an existing NPL install. A first install needs the full ROM ZIP for that
          phone. <Link to="/install">Read the install notes</Link> before you flash.
        </p>
      </div>
    </main>
  );
}
