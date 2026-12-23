# url_titles.rb — show the <title> of links posted in channels, fetched in
# the background with curl so the UI never blocks.

Zchat.register(name: "URL Titles", version: "1.0", author: "zchat",
               description: "Prints page titles for links (uses curl)")

cfg = Zchat.config
cfg.declare(:channels, "", "Only in these channels (space separated; empty = all)")
cfg.declare(:max_per_minute, 6, "Rate limit")
cfg.declare(:ignore_hosts, "localhost 127.0.0.1", "Never fetch from these hosts")

stamps = []

entities = { "&amp;" => "&", "&lt;" => "<", "&gt;" => ">", "&quot;" => '"', "&#39;" => "'" }

Zchat.on(:privmsg) do |ev|
  chan = ev[:target]
  next unless chan.start_with?("#", "&")
  only = cfg[:channels].split.map(&:downcase)
  next unless only.empty? || only.include?(chan.downcase)

  network = ev[:network]
  ev[:text].scan(%r{https?://[^\s<>"[:cntrl:]]+}).first(2).each do |url|
    host = url[%r{\Ahttps?://([^/:?#]+)}, 1].to_s.downcase
    next if cfg[:ignore_hosts].split.include?(host)
    stamps.reject! { |t| Time.now - t > 60 }
    break if stamps.size >= cfg[:max_per_minute]
    stamps << Time.now

    begin
      Zchat.spawn("curl", "-sL", "--max-time", "8", "-r", "0-65535",
                  "-A", "Mozilla/5.0 (zchat url_titles)", url, timeout: 10) do |body, status|
        title = status.success? && body[%r{<title[^>]*>(.*?)</title>}im, 1]
        if title
          title = title.gsub(/\s+/, " ").strip.gsub(/&(amp|lt|gt|quot|#39);/) { entities[$&] }
          Zchat.print("\x0314↳ #{title[0, 200]}\x0F", buffer: chan, network: network) unless title.empty?
        end
      end
    rescue Zchat::Error => e
      Zchat.log(e.message, level: :warn) # curl missing
      break
    end
  end
  nil
end
