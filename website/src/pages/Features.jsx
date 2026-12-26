import { Link } from "react-router-dom";
import { featureGroups } from "../data/features.js";

export default function Features() {
  return (
    <main className="section">
      <div className="wrap">
        <h1>What this ROM carries.</h1>
        <p className="lede">
          These items come from the NPL modules in this tree. A published ZIP only includes what was
          built into that ZIP. The public S23 OTA is from 22 December 2026, so later source changes
          are not in that file yet.
        </p>

        {featureGroups.map((group) => (
          <section className="feature-group" key={group.title}>
            <h2>{group.title}</h2>
            <ul className="feature-list">
              {group.items.map((item) => (
                <li key={item.title}>
                  <h3>{item.title}</h3>
                  <p>{item.body}</p>
                  {item.devices ? <p className="model">{item.devices}</p> : null}
                </li>
              ))}
            </ul>
          </section>
        ))}

        <p className="note">
          Device notes stay with the feature. <Link to="/changelog">See what changed</Link> on the
          NPL branch.
        </p>
      </div>
    </main>
  );
}
