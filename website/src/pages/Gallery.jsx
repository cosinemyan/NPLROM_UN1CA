import { photos } from "../data/gallery.js";

export default function Gallery() {
  return (
    <main className="section">
      <div className="wrap">
        <h1>Nepal, as the ROM ships it.</h1>
        <p className="lede">
          These are the photographs already used by the NPL wallpaper module. Credits stay with the
          original authors.
        </p>
        <div className="gallery gallery-full">
          {photos.map((photo) => (
            <figure className="photo" key={photo.src}>
              <img src={photo.src} alt={photo.alt} />
              <figcaption>
                {photo.caption} {photo.credit}{" "}
                {photo.license ? (
                  <a href={photo.license} target="_blank" rel="noopener">
                    License
                  </a>
                ) : null}{" "}
                {photo.source ? (
                  <a href={photo.source} target="_blank" rel="noopener">
                    Source
                  </a>
                ) : null}
              </figcaption>
            </figure>
          ))}
        </div>
        <p className="muted follow">CC BY and CC BY-SA images require attribution.</p>
      </div>
    </main>
  );
}
