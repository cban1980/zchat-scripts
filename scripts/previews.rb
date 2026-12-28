# frozen_string_literal: true

# previews.rb — link previews for the big picture, video, music and social sites.
#
# zchat itself previews pictures, YouTube and Spotify. This adds the rest. It is
# only a list: which links are posts, where to ask about one without logging in,
# and which domains the pictures come from. zchat does the fetching, when link
# previews are on in its preferences.
#
# In a link, "*" is any part and "#" a number; more may follow, except after "/$".
# No `ask` means the page itself (its og: title and picture). With `ask: false` nothing is
# asked, and `picture` is the address.

# On the page of a post, the title is who wrote it and the description what.
POST_TAGS = { title: "description", author: "title" }.freeze

PREVIEW_SITES = {
  # Social
  "X" => { links: ["x.com/*/status/#", "twitter.com/*/status/#", "x.com/i/web/status/#"],
           ask: "https://publish.x.com/oembed?omit_script=1&url={link}" }, # words only, no pictures
  "Instagram" => { links: ["instagram.com/p/*", "instagram.com/reel/*", "instagram.com/reels/*", "instagram.com/tv/*",
                           "instagram.com/*/p/*", "instagram.com/*/reel/*"],
                   ask: "https://www.instagram.com/api/v1/oembed/?url={link}",
                   pictures: ["cdninstagram.com", "fbcdn.net"] },
  "TikTok" => { links: ["tiktok.com/*/video/#", "tiktok.com/*/photo/#", "tiktok.com/t/*", "vm.tiktok.com/*", "vt.tiktok.com/*"],
                after: '"itemStruct":', title: "desc", author: "author.nickname",
                picture: ["video.cover", "imagePost.cover.imageURL.urlList.0"],
                pictures: ["tiktokcdn.com", "tiktokcdn-eu.com", "tiktokcdn-us.com"], video: true },
  "Facebook" => { links: ["facebook.com/reel/#", "facebook.com/watch?v=#", "facebook.com/*/videos/*", "facebook.com/*/posts/*",
                          "facebook.com/share/*/*", "fb.watch/*"], **POST_TAGS,
                  pictures: ["fbcdn.net", "fbsbx.com"] },
  "Threads" => { links: ["threads.com/*/post/*", "threads.net/*/post/*"], **POST_TAGS, pictures: ["cdninstagram.com", "fbcdn.net"] },
  "Bluesky" => { links: ["bsky.app/profile/*/post/*"], **POST_TAGS },
  "Mastodon" => { links: %w[mastodon.social mastodon.online mstdn.social mas.to fosstodon.org hachyderm.io infosec.exchange
                            mastodon.world techhub.social mastodon.art].map { |h| "#{h}/*/#" }, **POST_TAGS,
                  pictures: ["mastodon.social", "mastodon.online", "mstdn.social", "masto.host", "fosstodon.org", "hachyderm.io",
                             "infosec.exchange", "mastodon.world", "techhub.social", "mastodon.art", "mas.to"] },
  "Tumblr" => { links: ["tumblr.com/*/#", "*.tumblr.com/post/#"], **POST_TAGS },
  "Telegram" => { links: ["t.me/*/#", "t.me/s/*/#"], **POST_TAGS, pictures: ["telesco.pe", "telegram.org", "cdn-telegram.org"] },
  "Pinterest" => { links: %w[com se co.uk de fr es it ca].map { |t| "pinterest.#{t}/pin/*" } + ["pin.it/*"],
                   ask: "https://www.pinterest.com/oembed.json?url={link}", pictures: ["pinimg.com"] },

  # Video
  "Vimeo" => { links: ["vimeo.com/#", "vimeo.com/channels/*/#", "vimeo.com/showcase/#/video/#"],
               ask: "https://vimeo.com/api/oembed.json?url={link}", pictures: ["vimeocdn.com"], video: true },
  "Dailymotion" => { links: ["dailymotion.com/video/*", "dai.ly/*"],
                     ask: "https://www.dailymotion.com/services/oembed?format=json&url={link}", pictures: ["dmcdn.net"], video: true },
  "Twitch" => { links: ["twitch.tv/*/$"], ask: false,
                picture: "https://static-cdn.jtvnw.net/previews-ttv/live_user_{1}-640x360.jpg",
                pictures: ["static-cdn.jtvnw.net"], video: true }, # live channels
  "Kick" => { links: ["kick.com/*"], video: true },
  "Streamable" => { links: ["streamable.com/*/$"], ask: "https://api.streamable.com/oembed.json?url={link}", video: true },
  "Rumble" => { links: ["rumble.com/v*", "rumble.com/embed/*"], ask: "https://rumble.com/api/Media/oembed.json?url={link}",
                pictures: ["rumble.com", "1a-1791.com", "rmbl.ws"], video: true },
  "Odysee" => { links: ["odysee.com/@*/*"], ask: "https://odysee.com/$/oembed?format=json&url={link}",
                pictures: ["odycdn.com", "odysee.com"], video: true },
  "BitChute" => { links: ["bitchute.com/video/*"], ask: "https://api.bitchute.com/oembed/?format=json&url={link}", video: true },
  "Coub" => { links: ["coub.com/view/*"], ask: "https://coub.com/api/oembed.json?url={link}", video: true },
  "Medal" => { links: ["medal.tv/games/*/clips/*", "medal.tv/clips/*"], video: true },
  "Niconico" => { links: ["nicovideo.jp/watch/*"], pictures: ["nimg.jp"], video: true },
  "OK" => { links: ["ok.ru/video/#"], pictures: ["okcdn.ru", "mycdn.me"], video: true },
  "Rutube" => { links: ["rutube.ru/video/*"], ask: "https://rutube.ru/api/oembed/?format=json&url={link}",
                pictures: ["rutube.ru", "rtbcdn.ru"], video: true },
  "TED" => { links: ["ted.com/talks/*"], ask: "https://www.ted.com/services/v1/oembed.json?url={link}",
             pictures: ["tedcdn.com"], video: true },
  "Loom" => { links: ["loom.com/share/*"], ask: "https://www.loom.com/v1/oembed?url={link}", video: true },
  "PeerTube" => { links: %w[peertube.tv framatube.org tilvids.com].flat_map { |h| ["#{h}/w/*", "#{h}/videos/watch/*"] }, video: true },
  "Internet Archive" => { links: ["archive.org/details/*"] },

  # Pictures
  "Imgur" => { links: ["imgur.com/*/$"], ask: false, picture: "https://i.imgur.com/{1}.jpg" }, # not albums
  "Flickr" => { links: ["flickr.com/photos/*/#", "flic.kr/p/*"], pictures: ["staticflickr.com"] },
  "GIPHY" => { links: ["giphy.com/gifs/*", "giphy.com/clips/*"], ask: "https://giphy.com/services/oembed?url={link}" },
  "Tenor" => { links: ["tenor.com/view/*", "tenor.com/*/view/*"], ask: "https://tenor.com/oembed?url={link}" },
  "DeviantArt" => { links: ["deviantart.com/*/art/*"], ask: "https://backend.deviantart.com/oembed?format=json&url={link}",
                    pictures: ["wixmp.com", "deviantart.net"] },
  "pixiv" => { links: ["pixiv.net/artworks/#", "pixiv.net/*/artworks/#"] },
  "Gyazo" => { links: ["gyazo.com/*/$"], ask: "https://api.gyazo.com/api/oembed?url={link}" },
  "Lightshot" => { links: ["prnt.sc/*/$"], pictures: ["prntscr.com", "imgur.com"] },
  "ImgBB" => { links: ["ibb.co/*/$"] },
  "Postimages" => { links: ["postimg.cc/*/$"], pictures: ["postimg.cc"] },
  "9GAG" => { links: ["9gag.com/gag/*"], pictures: ["9cache.com"] },
  "Know Your Meme" => { links: ["knowyourmeme.com/memes/*"], pictures: ["kym-cdn.com"] },
  "Sketchfab" => { links: ["sketchfab.com/3d-models/*"], ask: "https://sketchfab.com/oembed?url={link}" },
  "Wikimedia Commons" => { links: ["commons.wikimedia.org/wiki/*"], pictures: ["wikimedia.org"] },
  "Wikipedia" => { links: ["*.wikipedia.org/wiki/*"], pictures: ["wikimedia.org"] },

  # Music and podcasts
  "SoundCloud" => { links: ["soundcloud.com/*/*"], ask: "https://soundcloud.com/oembed?format=json&url={link}",
                    pictures: ["sndcdn.com"] },
  "Apple Music" => { links: ["music.apple.com/*/*/*"], pictures: ["mzstatic.com"] },
  "Apple Podcasts" => { links: ["podcasts.apple.com/*/podcast/*"], ask: "https://podcasts.apple.com/api/oembed?url={link}",
                        pictures: ["mzstatic.com"] },
  "Deezer" => { links: %w[track album playlist artist].flat_map { |k| ["deezer.com/#{k}/#", "deezer.com/*/#{k}/#"] },
                ask: "https://api.deezer.com/oembed?url={link}", pictures: ["dzcdn.net"] },
  "TIDAL" => { links: ["tidal.com/browse/*/*", "tidal.com/track/#", "tidal.com/album/#"] },
  "Mixcloud" => { links: ["mixcloud.com/*/*"], ask: "https://www.mixcloud.com/oembed/?format=json&url={link}" },
  "Bandcamp" => { links: ["*.bandcamp.com/album/*", "*.bandcamp.com/track/*"], pictures: ["bcbits.com"] },
  "Audiomack" => { links: ["audiomack.com/*/song/*", "audiomack.com/*/album/*"] },
  "Spreaker" => { links: ["spreaker.com/episode/*", "spreaker.com/podcast/*"],
                  ask: "https://api.spreaker.com/oembed?format=json&url={link}",
                  pictures: ["d3wo5wojvuv7l.cloudfront.net"] },

  # Games and code
  "Steam" => { links: ["store.steampowered.com/app/#", "steamcommunity.com/sharedfiles/filedetails?id=#"],
               pictures: ["steamstatic.com", "steamusercontent.com", "akamaihd.net"] },
  "GitHub" => { links: ["github.com/*/*"], pictures: ["githubassets.com", "githubusercontent.com"] }
}.freeze

if defined?(Zchat)
  Zchat.register(name: "Previews", version: "1.0", author: "zchat",
                 description: "Link previews for #{PREVIEW_SITES.size} more sites: /previews")

  cfg = Zchat.config
  cfg.declare(:skip, "", "Sites to leave out, with commas between them (/previews lists them)")

  skipped = -> { cfg[:skip].to_s.split(",").map(&:strip).reject(&:empty?) }
  skip = ->(name) { skipped.call.any? { |s| s.casecmp?(name) } }
  tell = ->(text, ctx) { Zchat.print("\x0314[previews]\x0F #{text}", buffer: ctx[:buffer], network: ctx[:network]) }

  if Zchat.respond_to?(:preview_site)
    PREVIEW_SITES.each { |name, about| Zchat.preview_site(name, **about) unless skip.call(name) }

    Zchat.command("previews", "/previews: the sites; /previews off|on <site>") do |args, ctx|
      words = args.to_s.split
      verb = words.first.to_s.downcase
      name = PREVIEW_SITES.keys.find { |n| n.casecmp?(words.drop(1).join(" ")) }
      if verb.empty?
        off, on = PREVIEW_SITES.keys.partition(&skip)
        tell.call("on: #{on.join(", ")}", ctx) unless on.empty?
        tell.call("off: #{off.join(", ")}", ctx) unless off.empty?
        tell.call("Turn one off or on: /previews off <site>. Previews as a whole: Preferences, Link Previews.", ctx)
      elsif !%w[on off].include?(verb) || name.nil?
        tell.call("/previews off <site> or /previews on <site>, with a name from /previews", ctx)
      else
        rest = skipped.call.reject { |s| s.casecmp?(name) }
        cfg[:skip] = (verb == "off" ? rest + [name] : rest).join(", ")
        verb == "off" ? Zchat.remove_preview_site(name) : Zchat.preview_site(name, **PREVIEW_SITES[name])
        tell.call("#{name} is #{verb}", ctx)
      end
    end
  else
    Zchat.print("\x0314[previews]\x0F This script needs a zchat newer than 0.2.18")
  end
end
