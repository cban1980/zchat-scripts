# frozen_string_literal: true

# share.rb — screenshots and files to your own web server, link back to you.
#
# In zchat: /shot, /share (see /share help). On its own, for a hotkey:
#   ruby share.rb shot            pick an area; the link goes to the clipboard
#   ruby share.rb file photo.jpg
# zchat runs it the second way too, so nothing here blocks the client.

SHARE_OPTIONS = [
  [:folder, "", "Folder the web server shows (or smb://host/share/folder)", :folder],
  [:url, "", "Web address of that folder, e.g. https://example.org/u"],
  [:keep_names, false, "Keep file names in links (a random part is always added)"],
  [:strip_metadata, true, "Remove location, camera and other metadata from pictures and videos"],
  [:hide_listing, true, "Put an empty index.html in the folder, so visitors can't list it"],
  [:max_mb, 500, "Largest file, in MB"],
  [:screenshots, "~/Pictures/Screenshots", "/share last: folder with your screenshots", :folder],
  [:recordings, "~/Videos", "/share last: folder with your recordings", :folder],
  [:dropped_files, true, "Share files dropped on the chat and pictures pasted with Ctrl+V (zchat after 0.2.17)"],
  [:fallback, false, "When your server can't be reached, upload to a public site instead, for at most 30 days (/share sites lists them)"],
  [:ruby, "ruby", "Ruby that does the work in the background"]
].freeze

if defined?(Zchat)
  require "json"

  Zchat.register(name: "Share", version: "1.0", author: "zchat",
                 description: "Screenshots and files to your own web server: /shot, /share")

  cfg = Zchat.config
  SHARE_OPTIONS.each do |key, default, help, type|
    cfg.declare(key, default, help, type: type)
  rescue Zchat::Error
    cfg.declare(key, default, help) # zchat 0.2.17 and older: no button to choose a folder
  end

  worker = File.expand_path(__FILE__)
  last_url = nil
  shooting = false

  tell = lambda do |text, ctx|
    Zchat.print("\x0314[share]\x0F #{text}", buffer: ctx[:buffer], network: ctx[:network])
  end

  # Runs this file outside zchat; the block gets its answer (a Hash).
  work = lambda do |args, ctx, &done|
    env = { "ZCHAT_SHARE_SETTINGS" => Zchat.settings_path, "ZCHAT_SHARE_JSON" => "1" }
    Zchat.spawn(env, cfg[:ruby], "--", worker, *args, timeout: 1800) do |out, _status|
      answer = begin
        JSON.parse(out.to_s.lines.last.to_s, symbolize_names: true)
      rescue JSON::ParserError
        { error: "it stopped without an answer: #{out.to_s.strip[-200..] || out.to_s.strip}" }
      end
      if answer[:error]
        tell.call(answer[:error], ctx)
        done.call(nil)
      else
        done.call(answer) unless answer[:cancelled] && args.first != "shot"
      end
    end
  rescue Zchat::Error => e
    tell.call("can't run #{cfg[:ruby]}: #{e.message}", ctx)
    done.call(nil)
  end

  post = lambda do |url, text, ctx|
    Zchat.exec("/msg #{ctx[:buffer]} #{[text, url].reject(&:empty?).join(" ")}",
               buffer: ctx[:buffer], network: ctx[:network])
  end

  kind = lambda do |ctx|
    b = Zchat.buffers.find { |x| x[:network] == ctx[:network] && x[:name].casecmp?(ctx[:buffer].to_s) }
    b && b[:kind].to_sym
  end

  finished = lambda do |answer, ctx, send_it, text = ""|
    next unless answer && answer[:url]
    last_url = answer[:url]
    Zchat.copy(last_url)
    tell.call(answer[:warning], ctx) if answer[:warning]
    if send_it
      post.call(last_url, text, ctx)
    else
      tell.call("#{answer[:name]} (#{answer[:size]}): #{last_url} (copied; /share send posts it here)", ctx)
    end
  end

  # Folder and web address in two windows, instead of typing in the settings.
  setup = lambda do |ctx, &after|
    work.call(["setup"], ctx) do |answer|
      next unless answer && answer[:folder]
      cfg[:folder] = answer[:folder]
      cfg[:url] = answer[:url]
      tell.call("ready: files go to #{answer[:folder]} and are shown at #{answer[:url]}", ctx)
      after&.call
    end
  end

  # Runs the block, after the setup if that hasn't been done.
  ready = lambda do |ctx, &block|
    if cfg[:folder].to_s.empty? || cfg[:url].to_s.empty?
      tell.call("first, choose the folder your web server shows", ctx)
      setup.call(ctx, &block)
    else
      block.call
    end
  end

  can_post = lambda do |ctx|
    ok = %i[channel query].include?(kind.call(ctx))
    tell.call("there is nobody to send to in this buffer", ctx) unless ok
    ok
  end

  shoot = lambda do |args, ctx|
    send_it = !args.delete("send").nil?
    next if send_it && !can_post.call(ctx)
    ready.call(ctx) do
      if shooting
        tell.call("a screenshot is already being taken", ctx)
      else
        shooting = true
        work.call(["shot", *args], ctx) do |answer|
          shooting = false
          finished.call(answer, ctx, send_it)
        end
      end
    end
  end

  upload = lambda do |args, ctx|
    ready.call(ctx) do
      tell.call("uploading…", ctx) if args.first == "file"
      work.call(args, ctx) { |answer| finished.call(answer, ctx, false) }
    end
  end

  remove = lambda do |number, ctx|
    work.call(["delete", number], ctx) do |answer|
      next unless answer
      last_url = nil if last_url == answer[:url]
      tell.call(answer[:message], ctx)
    end
  end

  help = [
    "/share area — mark an area of the screen (Enter accepts, Esc cancels)    /share screen — the whole monitor",
    "/share area 5 — after five seconds    /share area send — post the link here at once    /shot is short for /share area",
    "/share — choose a file    /share <path> — share that file",
    "/share clip — the picture or file you copied    /share last — your newest screenshot or recording",
    "/share send [text] — post the last link here, after the text",
    "/share list — what you have shared    /share delete <number> — take it down    /share undo — the last one",
    "/share setup — choose the server's folder and address    /share settings — everything else"
  ]

  Zchat.command("shot", "/shot [area|screen] [seconds] [send] — share a screenshot") do |args, ctx|
    shoot.call(args.to_s.split, ctx)
  end

  Zchat.command("share", "/share [area|screen|path|clip|last|send|list|delete|undo|setup|settings|help] — share screenshots and files by link") do |args, ctx|
    args = args.to_s.strip
    word, rest = args.split(/\s+/, 2)
    rest = rest.to_s
    case word
    when nil then upload.call(["choose"], ctx)
    when "clip", "last"
      rest.empty? ? upload.call([word], ctx) : tell.call("/share #{word} takes nothing after it", ctx)
    when "area", "screen" then shoot.call(args.split, ctx)
    when "send"
      if last_url.nil?
        tell.call("nothing shared yet", ctx)
      elsif can_post.call(ctx)
        post.call(last_url, rest, ctx)
      end
    when "list"
      work.call(["list"], ctx) do |answer|
        next unless answer
        text = answer[:items].map { |i| "\x02#{i[:number]}\x02  #{i[:at]}  #{i[:name]}\n    #{i[:url]}" }.join("\n")
        text = "Nothing shared yet." if text.empty?
        Zchat.popup(text, title: "Shared, newest first (/share delete <number>)", id: "share",
                          buffer: ctx[:buffer], network: ctx[:network])
      end
    when "delete"
      rest.match?(/\A[1-9]\d*\z/) ? remove.call(rest, ctx) : tell.call("which one? /share list shows the numbers", ctx)
    when "undo" then remove.call("1", ctx)
    when "setup" then setup.call(ctx)
    when "sites" then work.call(["sites"], ctx) { |answer| tell.call(answer[:message], ctx) if answer }
    when "settings" then Zchat.open_settings
    when "help" then help.each { |line| tell.call(line, ctx) }
    else upload.call(["file", args], ctx)
    end
  end

  # Files dropped on the chat or pasted, uploaded one after the other.
  drops = []    # [[path, …], ctx] for each drop waiting
  arriving = [] # the paths of a drop zchat is still telling about
  dropping = false

  next_drop = lambda do
    paths, ctx = drops.shift
    dropping = !paths.nil?
    next unless paths
    urls = []
    step = lambda do
      path = paths.shift
      if path
        work.call(["file", path], ctx) do |answer|
          finished.call(answer, ctx, false)
          urls << answer[:url] if answer && answer[:url]
          step.call
        end
      else
        if urls.size > 1
          last_url = urls.join(" ")
          Zchat.copy(last_url)
          tell.call("copied all #{urls.size} links; /share send posts them here", ctx)
        end
        next_drop.call
      end
    end
    step.call
  end

  Zchat.on(:file) do |ev|
    next unless cfg[:dropped_files]
    ctx = { buffer: ev[:buffer], network: ev[:network] }
    arriving = [] if ev[:number] == "1"
    arriving << ev[:path]
    next unless ev[:number] == ev[:count]
    paths = arriving
    if paths.size > 10
      tell.call("#{paths.size} files at once is too many; drop at most 10", ctx)
      next
    end
    ready.call(ctx) do
      tell.call(ev[:pasted] ? "uploading the pasted picture…" : paths.size == 1 ? "uploading #{File.basename(paths[0])}…" : "uploading #{paths.size} files…", ctx)
      drops << [paths, ctx]
      next_drop.call unless dropping
    end
  end

  # A menu entry is chosen for a buffer, not from an input line.
  %i[channel query].each do |menu|
    here = ->(m) { { buffer: m[:buffer] || m[:channel] || m[:nick], network: m[:network] } }
    Zchat.menu(menu, "Share/Area of the screen…") { |m| shoot.call(["area"], here.call(m)) }
    Zchat.menu(menu, "Share/Whole monitor") { |m| shoot.call(["screen"], here.call(m)) }
    Zchat.menu(menu, "Share/File…") { |m| upload.call(["choose"], here.call(m)) }
    Zchat.menu(menu, "Share/Newest screenshot or recording") { |m| upload.call(["last"], here.call(m)) }
    Zchat.menu(menu, "Share/Set up…") { |m| setup.call(here.call(m)) }
    Zchat.menu(menu, "Share/Settings…") { Zchat.open_settings }
  end
else
  require "etc"
  require "fileutils"
  require "json"
  require "net/http"
  require "open3"
  require "securerandom"
  require "socket"
  require "tmpdir"
  require "uri"

  # The part that does the work: capture, clean, upload, check, remember.
  class Share
    class Failed < StandardError; end
    class Cancelled < StandardError; end
    class Unreachable < Failed; end

    # Public sites for when your own server is away, tried in order: first the
    # ones that show the picture itself and can delete it again. `answer` finds
    # the link and the key for deleting in what the site says; `drop` makes the
    # request that deletes.
    Site = Struct.new(:name, :address, :field, :form, :max_bytes, :pictures, :days, :answer, :drop, keyword_init: true)
    WEB_PICTURES = %w[png jpg jpeg gif webp].freeze
    SITES = [
      Site.new(name: "basepic.com", address: "https://basepic.com/api/v1/images", field: "image",
               form: { "expires_in_days" => "30" }, max_bytes: 16_000_000, pictures: true, days: 30,
               answer: ->(res) { JSON.parse(res.body).values_at("image_url", "delete_key") },
               drop: lambda { |site, url, key|
                 Net::HTTP::Delete.new(URI("#{site.address}/#{url.split("/")[-2]}"), "X-Delete-Key" => key)
               }),
      Site.new(name: "pixelvault.dev", address: "https://api.pixelvault.dev/v1/images", field: "file",
               form: {}, max_bytes: 5_000_000, pictures: true, days: 30,
               answer: ->(res) { JSON.parse(res.body)["data"].values_at("url", "delete_token") },
               drop: lambda { |site, url, key|
                 Net::HTTP::Delete.new(URI("#{site.address}/#{File.basename(url, ".*")}"), "Authorization" => "Bearer #{key}")
               }),
      Site.new(name: "envs.sh", address: "https://envs.sh/", field: "file",
               form: { "secret" => "", "expires" => "720" }, max_bytes: 2_000_000, days: 30,
               answer: ->(res) { [res.body.strip, res["x-token"]] },
               drop: lambda { |site, url, key|
                 Net::HTTP::Post.new(URI(site.address + URI(url).path.delete_prefix("/"))).tap do |r|
                   r.set_form([["token", key], ["delete", ""]], "multipart/form-data")
                 end
               }),
      # These show a page with the file on it.
      Site.new(name: "tmpfiles.org", address: "https://tmpfiles.org/api/v1/upload", field: "file",
               form: { "expire" => "172800" }, max_bytes: 100_000_000, days: 2,
               answer: ->(res) { [JSON.parse(res.body).dig("data", "url"), nil] }),
      Site.new(name: "temp.sh", address: "https://temp.sh/upload", field: "file",
               form: {}, max_bytes: 4_000_000_000, days: 3,
               answer: ->(res) { [res.body.strip, nil] })
    ].freeze

    PICTURES = %w[jpg jpeg png webp tif tiff heic avif].freeze
    VIDEOS = %w[mp4 m4v mov mkv webm].freeze
    # A browser would run these as pages of your site.
    PAGES = %w[html htm xhtml shtml svg xml xsl php js mjs].freeze
    SECRETS = %w[pem key kdbx kdb gpg pgp ppk p12 pfx ovpn keystore].freeze
    CLIPBOARD = { "image/png" => "png", "image/jpeg" => "jpg", "image/webp" => "webp", "image/gif" => "gif" }.freeze

    def initialize
      @settings = SHARE_OPTIONS.to_h { |key, default, _| [key, default] }.merge(saved)
    end

    def run(argv)
      command, *args = argv.map { |a| a.dup.force_encoding("UTF-8") }
      case command
      when "shot" then shot(args)
      when "file" then file(args.join(" "))
      when "choose" then file(choose)
      when "clip" then clip
      when "last" then last
      when "list" then { items: listing }
      when "delete" then delete(args.first.to_i)
      when "undo" then delete(1)
      when "setup" then setup
      when "sites" then { message: "tried in this order: #{SITES.map(&:name).join(", ")}" }
      else raise Failed, "usage: share.rb shot [area|screen] [seconds] | file <path> | choose | clip | last | list | delete <number> | undo | setup | sites"
      end
    end

    private

    def saved
      path = ENV["ZCHAT_SHARE_SETTINGS"] ||
             File.join(ENV["XDG_CONFIG_HOME"] || File.expand_path("~/.config"), "zchat", "script_settings.json")
      all = JSON.parse(File.read(path))
      (all[File.basename(__FILE__, ".rb")] || {}).transform_keys(&:to_sym)
    rescue Errno::ENOENT, JSON::ParserError
      {}
    end

    # --- what to share ------------------------------------------------------

    def shot(args)
      seconds = args.find { |a| a.match?(/\A\d+\z/) }
      mode = (args - [seconds]).first || "area"
      raise Failed, "/shot #{mode}? It is area or screen" unless %w[area screen].include?(mode)
      raise Failed, "wait at most 60 seconds" if seconds.to_i > 60

      server # say what is wrong before you pick an area
      sleep seconds.to_i
      in_tmp do |dir|
        path = File.join(dir, "shot.png")
        tool?("flameshot") ? flameshot(mode, path) : slurp(mode, path)
        upload(path, "screenshot.png")
      end
    end

    # Mark an area, draw on it, Enter; Esc cancels.
    def flameshot(mode, path)
      number = monitor
      command = if mode == "screen" then ["screen"]
                elsif number then ["screen", "--edit"]
                else ["gui"]
                end
      command += ["--number", number.to_s] if number
      system("flameshot", *command, "--raw", in: File::NULL, out: path, err: File::NULL)
      # It also writes nothing, or not a picture, when it is cancelled.
      raise Cancelled unless File.size?(path) && File.binread(path, 8) == "\x89PNG\r\n\x1A\n".b
    end

    # Flameshot's number for the monitor in use, on Hyprland: its order is the
    # one the monitors were added in. Elsewhere on Wayland Flameshot asks.
    def monitor
      return unless ENV["HYPRLAND_INSTANCE_SIGNATURE"] && tool?("hyprctl")
      JSON.parse(capture("hyprctl", "monitors", "-j").first).sort_by { |m| m["id"] }.index { |m| m["focused"] }
    rescue JSON::ParserError
      nil
    end

    def slurp(mode, path)
      out, ok = capture("slurp", *(mode == "screen" ? %w[-o -r] : []))
      where = out.strip
      raise Cancelled unless ok && where.match?(/\A-?\d+,-?\d+ [1-9]\d*x[1-9]\d*\z/)
      sleep 0.2 # its overlay fades
      run!("grim", "-g", where, path)
    end

    def choose
      server
      out, ok = capture("zenity", "--file-selection", "--title=Share a file")
      raise Cancelled unless ok && !out.strip.empty?
      out.chomp
    end

    def clip
      types = capture(*(wayland? ? %w[wl-paste --list-types] : %w[xclip -selection clipboard -o -t TARGETS])).first.lines.map(&:strip)
      # A copied file is also offered as text or a thumbnail: look for it first.
      if types.include?("text/uri-list")
        uris = capture(*paste("text/uri-list")).first.lines.map(&:strip)
        uris = uris.reject { |l| l.empty? || l.start_with?("#") }
        raise Failed, "you copied #{uris.size} files; share them one at a time" if uris.size > 1
        return file(URI::DEFAULT_PARSER.unescape(uris[0].sub(%r{\Afile://[^/]*}, "")).force_encoding("UTF-8")) if uris[0]&.start_with?("file://")
      end
      type = CLIPBOARD.keys.find { |t| types.include?(t) }
      raise Failed, "there is no picture or file in the clipboard" unless type
      in_tmp do |dir|
        path = File.join(dir, "clip.#{CLIPBOARD[type]}")
        run!(*paste(type), out: path)
        upload(path, "clipboard.#{CLIPBOARD[type]}")
      end
    end

    def paste(type) = wayland? ? ["wl-paste", "--no-newline", "--type", type] : ["xclip", "-selection", "clipboard", "-o", "-t", type]

    def last
      dirs = @settings.values_at(:screenshots, :recordings).map(&:to_s).reject(&:empty?).map { |d| File.expand_path(d) }
      files = dirs.flat_map { |d| Dir.children(d).map { |f| File.join(d, f) } rescue [] }
      files = files.select { |f| File.file?(f) && (PICTURES + VIDEOS + %w[gif]).include?(extension(f)) && !File.basename(f).start_with?(".") }
      newest = files.max_by { |f| File.mtime(f) }
      raise Failed, "no picture or video in #{dirs.join(" or ")}" unless newest
      file(newest)
    end

    def file(path)
      path = path.strip.sub(/\A(["'])(.*)\1\z/m, '\2')
      raise Failed, "which file?" if path.empty?
      begin
        path = File.realpath(File.expand_path(path))
      rescue SystemCallError, ArgumentError
        raise Failed, "no such file: #{path}"
      end
      raise Failed, "#{File.basename(path)} is a folder" if File.directory?(path)
      raise Failed, "#{File.basename(path)} is not a normal file" unless File.file?(path)
      raise Failed, "#{File.basename(path)} can't be read" unless File.readable?(path)
      if path.split("/").any? { |part| part.start_with?(".") } || SECRETS.include?(extension(path)) ||
         File.basename(path).match?(/\Aid_[a-z0-9]+\z/)
        raise Failed, "#{File.basename(path)} is hidden or looks like a key, so it is not shared. Copy it under another name if you mean it"
      end
      upload(path, File.basename(path))
    end

    # --- setup --------------------------------------------------------------

    def setup
      folder = ask("--file-selection", "--directory", "--title=The folder your web server shows",
                   "--filename=#{setup_start}/")
      url = @settings[:url].to_s
      loop do
        url = ask("--entry", "--title=Share", "--width=460", "--entry-text=#{url}",
                  "--text=The web address of #{File.basename(folder)}, for example https://example.org/#{File.basename(folder)}")
        url = "https://#{url}" unless url.match?(%r{\Ahttps?://}i)
        url = url.chomp("/")
        problem = try_out(folder, url)
        break unless problem
        # Try another address, or give up.
        capture("zenity", "--question", "--title=Share", "--no-markup", "--ok-label=Try again", "--cancel-label=Cancel",
                "--text=#{url} doesn't show that folder: #{problem}").last or raise Cancelled
      end
      { folder: as_smb(folder), url: url }
    end

    def ask(*args)
      out, ok = capture("zenity", *args)
      raise Cancelled unless ok && !out.strip.empty?
      out.strip
    end

    # Where the picker opens: the folder set now, or the connected network disks.
    def setup_start
      now = @settings[:folder].to_s
      disks = File.join(ENV["XDG_RUNTIME_DIR"] || "/run/user/#{Process.uid}", "gvfs")
      [(File.expand_path(now) unless now.empty? || now.start_with?("smb://")),
       (Dir.children(disks).any? ? disks : nil if File.directory?(disks)), Dir.home].compact.find { |d| File.directory?(d) }
    end

    # Puts a small file in the folder and looks for it at the address.
    def try_out(folder, url)
      name = "#{SecureRandom.alphanumeric(12)}.txt"
      path = File.join(folder, name)
      File.write(path, "zchat")
      readable(path)
      check("#{url}/#{name}", 5)
    rescue SystemCallError => e
      raise Failed, "can't write in that folder: #{e.message}"
    ensure
      File.delete(path) if path && File.exist?(path) rescue nil
    end

    # A network disk chosen in the file picker: as smb://, so that it can be
    # connected when it isn't.
    def as_smb(folder)
      folder.sub(%r{\A/.*/gvfs/smb-share:server=([^,/]+),share=([^,/]+)(?=/)}, 'smb://\1/\2')
    end

    # --- to the server ------------------------------------------------------

    # The folder on the server; nil when it can't be reached but a public site
    # may be used instead.
    def server
      target
    rescue Unreachable => e
      raise Failed, "#{e.message}. (/share settings: fallback uploads to a public site instead)" unless @settings[:fallback]
      @away = e.message
      nil
    end

    # The folder on the server, mounted and there.
    def target
      @target ||= begin
        folder = @settings[:folder].to_s.strip.chomp("/")
        if folder.empty? || !@settings[:url].to_s.match?(%r{\Ahttps?://[^/\s]+})
          raise Failed, "not set up yet: set folder and url in /share settings"
        end
        folder = as_smb(folder)
        path = folder.start_with?("smb://") ? mounted(folder) : File.expand_path(folder)
        # Only the last folder is made: if more is missing, the disk isn't mounted.
        raise Unreachable, "#{File.dirname(path)} is not there. Is the disk mounted?" unless File.directory?(File.dirname(path))
        unless File.directory?(path)
          Dir.mkdir(path)
          readable(path, 0o755)
        end
        index = File.join(path, "index.html")
        if @settings[:hide_listing] && !File.exist?(index)
          File.write(index, "")
          readable(index)
        end
        path
      rescue SystemCallError => e
        raise Unreachable, "can't use the server's folder: #{e.message}"
      end
    end

    def mounted(folder)
      host, share, rest = folder.delete_prefix("smb://").split("/", 3)
      raise Failed, "folder should look like smb://host/share/folder" unless host && share && rest
      answering(host)
      runtime = ENV["XDG_RUNTIME_DIR"] || "/run/user/#{Process.uid}"
      root = File.join(runtime, "gvfs", "smb-share:server=#{host.downcase},share=#{share.downcase}")
      unless File.directory?(root)
        out, ok = capture("timeout", "20", "gio", "mount", "smb://#{host}/#{share}", err: true)
        ok ||= File.directory?(root)
        raise Unreachable, "can't connect to #{host}: open it once in Files (#{out.strip.lines.last.to_s.strip})" unless ok
      end
      File.join(root, rest)
    end

    # A mounted disk whose server is gone makes programs hang, so knock first.
    def answering(host)
      name, port = host.split(":", 2)
      Socket.tcp(name, (port || 445).to_i, connect_timeout: 4, &:close)
    rescue SocketError
      nil # a name only the file manager knows
    rescue SystemCallError
      raise Unreachable, "#{name} doesn't answer"
    end

    # The web server runs as another user. (Network disks set their own modes.)
    def readable(path, mode = 0o644)
      File.chmod(mode, path)
    rescue SystemCallError
      nil
    end

    def upload(path, name)
      size = File.size(path)
      raise Failed, "#{name} is empty" if size.zero?
      raise Failed, "#{name} is #{human(size)}; the limit is #{@settings[:max_mb]} MB" if size > @settings[:max_mb].to_i * 1_000_000
      folder = server
      in_tmp do |dir|
        path = clean(path, dir)
        size = File.size(path)
        remote = link_name(name, path)
        next elsewhere(path, name, remote) unless folder
        part = File.join(folder, ".#{remote}.part")
        full = File.join(folder, remote)
        begin
          FileUtils.copy_file(path, part)
          raise Failed, "the upload was cut short" unless File.size(part) == size
          readable(part)
          File.rename(part, full)
        rescue SystemCallError => e
          raise Failed, "the upload failed: #{e.message}" unless @settings[:fallback]
          @away = "the upload to it failed: #{e.message}"
          next elsewhere(path, name, remote)
        ensure
          File.delete(part) if File.exist?(part) rescue nil
        end
        url = "#{@settings[:url].strip.chomp("/")}/#{remote}"
        problem = check(url, size)
        if problem
          sleep 2 # a hiccup?
          problem = check(url, size)
        end
        if problem && @settings[:fallback]
          @away = "#{URI(url).host} doesn't show the file: #{problem}"
          File.delete(full) rescue nil
          next elsewhere(path, name, remote)
        end
        remember(url: url, file: remote, name: name, at: Time.now.to_i)
        answer = { url: url, name: name, size: human(size) }
        answer[:warning] = "uploaded, but the link doesn't work: #{problem}. Check url in /share settings" if problem
        answer
      end
    end

    # To the first public site that takes it. It only gets to see the random name.
    def elsewhere(path, name, remote)
      size = File.size(path)
      fitting = SITES.select { |site| size <= site.max_bytes && (!site.pictures || WEB_PICTURES.include?(extension(remote))) }
      problems = fitting.map do |site|
        url, key = send_to(site, path, remote)
        till = Time.now + site.days * 86_400
        remember(url: url, site: site.name, key: key, name: name, at: Time.now.to_i, until: till.to_i)
        return { url: url, name: name, size: human(size),
                 warning: "your server can't be used (#{@away}), so this went to #{site.name}: public for anyone with the link, " \
                          "until #{till.strftime("%Y-%m-%d")}#{key ? " or /share undo" : "; it can't be deleted earlier"}" }
      rescue StandardError => e
        "#{site.name}: #{e.message}"
      end
      problems << "too big" if fitting.empty?
      raise Failed, "your server can't be used (#{@away}), and no public site took it (#{problems.join("; ")})"
    end

    def send_to(site, path, remote)
      File.open(path, "rb") do |io|
        req = Net::HTTP::Post.new(URI(site.address))
        req.set_form([*site.form.to_a, [site.field, io, { filename: remote }]], "multipart/form-data")
        url, key = site.answer.call(ask_site(req))
        # Its own https address, or it isn't an answer.
        host = site.name.gsub(".", "\\.")
        raise "no link in its answer" unless url.to_s.match?(%r{\Ahttps://([a-z0-9-]+\.)*#{host}/[\w./-]+\z})
        [url, key]
      end
    end

    def ask_site(req)
      uri = req.uri
      req["User-Agent"] = "share.rb"
      res = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 6, write_timeout: 60, read_timeout: 60) { |h| h.request(req) }
      raise "it says #{res.code}" unless res.is_a?(Net::HTTPSuccess)
      res
    end

    # A copy without metadata, or the file itself when there is none to remove.
    def clean(path, dir)
      ext = extension(path)
      return path unless @settings[:strip_metadata]
      from = File.join(dir, "in.#{ext}")
      to = File.join(dir, "out.#{ext}")
      if PICTURES.include?(ext)
        FileUtils.copy_file(path, from)
        # Turned the right way up first: that is metadata too. Colours stay.
        cmd = ["magick", from, "-auto-orient", "+profile", "!icc,*", "+set", "comment",
               "-define", "png:exclude-chunks=tEXt,zTXt,iTXt,eXIf,date,tIME", to]
      elsif VIDEOS.include?(ext)
        FileUtils.copy_file(path, from)
        cmd = ["ffmpeg", "-v", "error", "-nostdin", "-i", from, "-map", "0:v?", "-map", "0:a?", "-map", "0:s?",
               "-c", "copy", "-map_metadata", "-1", "-map_chapters", "-1", *(%w[mp4 m4v mov].include?(ext) ? %w[-movflags +faststart] : []), to]
      else
        return path
      end
      out, ok = capture(*cmd, err: true)
      return to if ok && File.size?(to)
      why = tool?(cmd[0]) ? out.lines.last.to_s.strip : "#{cmd[0]} is not installed"
      raise Failed, "not shared: its metadata can't be removed (#{why}). /share settings can turn that off"
    end

    def link_name(name, path)
      ext = extension(path)
      ext = "txt" if PAGES.include?(ext)
      ext = "" unless ext.match?(/\A[a-z0-9]{1,8}\z/)
      stem = SecureRandom.alphanumeric(12)
      if @settings[:keep_names]
        words = File.basename(name, ".*").unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").gsub(/[^A-Za-z0-9]+/, "-").gsub(/\A-|-\z/, "")[0, 60]
        stem = "#{words}-#{stem}" unless words.empty?
      end
      ext.empty? ? stem : "#{stem}.#{ext}"
    end

    # nil if the link works. The query keeps this visit out of the way of
    # caches such as Cloudflare's: a cached file outlives /share delete.
    def check(url, size)
      code, length = head("#{url}?#{SecureRandom.hex(8)}")
      return "the server says #{code}" unless code == 200
      "it is another file" if length && length != size
    rescue StandardError => e
      e.message
    end

    def head(url)
      uri = URI(url)
      res = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 8, read_timeout: 8) do |http|
        http.head(uri.request_uri, "Accept-Encoding" => "identity")
      end
      [res.code.to_i, res["content-length"]&.to_i]
    end

    # --- what was shared ----------------------------------------------------

    def history_file
      File.join(ENV["XDG_STATE_HOME"] || File.expand_path("~/.local/state"), "zchat-share", "history.json")
    end

    # The block may change the list, newest first.
    def history
      FileUtils.mkdir_p(File.dirname(history_file), mode: 0o700)
      File.open(history_file, File::RDWR | File::CREAT, 0o600) do |f|
        f.flock(File::LOCK_EX)
        text = f.read
        items = text.empty? ? [] : JSON.parse(text, symbolize_names: true)
        before = items.dup
        items.reject! { |i| i[:until] && i[:until] < Time.now.to_i } # gone from the public site
        result = yield items
        if items != before
          f.rewind
          f.write(JSON.pretty_generate(items))
          f.truncate(f.pos)
        end
        result
      end
    rescue JSON::ParserError
      raise Failed, "#{history_file} is damaged; move it away to start over"
    end

    def remember(item) = history { |items| items.unshift(item) }

    def listing
      history(&:dup).first(20).each_with_index.map do |i, n|
        { number: n + 1, at: Time.at(i[:at]).strftime("%Y-%m-%d %H:%M"), name: i[:until] ? "#{i[:name]} (on #{i[:site]})" : i[:name], url: i[:url] }
      end
    end

    def delete(number)
      item = history { |items| number.positive? ? items[number - 1] : nil }
      raise Failed, "there is no number #{number} in /share list" unless item
      return delete_elsewhere(item) if item[:site]
      path = File.join(target, File.basename(item[:file]))
      # A server that is still sending the file holds on to it for some seconds.
      deadline = Time.now + 20
      while File.exist?(path)
        raise Failed, "#{item[:name]} can't be deleted right now; try again in a minute" if Time.now > deadline
        begin
          File.delete(path)
        rescue Errno::ENOENT
          break
        rescue SystemCallError
          nil
        end
        sleep 0.5
      end
      history { |items| items.reject! { |i| i[:file] == item[:file] } }
      { url: item[:url], message: "deleted #{item[:name]}#{leftover(item[:url])}" }
    end

    def delete_elsewhere(item)
      site = SITES.find { |x| x.name == item[:site] }
      gone = Time.at(item[:until]).strftime("%Y-%m-%d")
      raise Failed, "#{item[:name]} is on #{item[:site]}, which can't delete it; it goes away #{gone}" unless site&.drop && item[:key]
      begin
        ask_site(site.drop.call(site, item[:url], item[:key]))
      rescue StandardError => e
        raise Failed, "#{item[:site]} didn't delete #{item[:name]}: #{e.message}. It goes away #{gone}"
      end
      history { |items| items.reject! { |i| i[:url] == item[:url] } }
      { url: item[:url], message: "deleted #{item[:name]} from #{item[:site]}" }
    end

    # Is a deleted link still answering?
    def leftover(url)
      8.times do
        break if head("#{url}?#{SecureRandom.hex(8)}")[0] == 404
        sleep 1
      end
      head(url)[0] == 200 ? ", but a cache in front of the server (Cloudflare?) still has a copy, usually for some hours" : ""
    rescue StandardError
      ""
    end

    # --- helpers ------------------------------------------------------------

    def wayland? = !ENV["WAYLAND_DISPLAY"].to_s.empty?

    def in_tmp(&block) = Dir.mktmpdir("zchat-share-", &block)

    def extension(path) = File.extname(path).delete_prefix(".").downcase

    def human(bytes)
      return "#{bytes} bytes" if bytes < 1000
      bytes < 1_000_000 ? "#{(bytes / 1000.0).round} kB" : "#{(bytes / 1_000_000.0).round(1)} MB"
    end

    def tool?(name) = ENV["PATH"].split(":").any? { |d| File.executable?(File.join(d, name)) }

    def capture(*cmd, err: false)
      out, status = err ? Open3.capture2e(*cmd, stdin_data: "") : Open3.capture2(*cmd, stdin_data: "", err: File::NULL)
      [out.scrub, status.success?]
    rescue Errno::ENOENT
      raise Failed, "#{cmd[0]} is not installed"
    end

    def run!(*cmd, out: File::NULL)
      ok = system(*cmd, in: File::NULL, out: out, err: File::NULL)
      raise Failed, "#{cmd[0]} is not installed" if ok.nil?
      raise Failed, "#{cmd[0]} failed" unless ok
    end
  end

  Encoding.default_external = Encoding::UTF_8 # also without a UTF-8 locale
  File.umask(0o077)
  answer = begin
    Share.new.run(ARGV)
  rescue Share::Cancelled
    { cancelled: true }
  rescue Share::Failed => e
    { error: e.message }
  rescue StandardError => e
    { error: "#{e.class}: #{e.message}" }
  end

  if ENV["ZCHAT_SHARE_JSON"]
    puts JSON.generate(answer)
  else
    # From a hotkey or a terminal: clipboard and a desktop notification.
    text = answer[:error] || answer[:message] || answer[:url]
    if answer[:items]
      answer[:items].each { |i| puts "#{i[:number]}  #{i[:at]}  #{i[:name]}  #{i[:url]}" }
    elsif text
      puts text
      copy = ENV["WAYLAND_DISPLAY"].to_s.empty? ? %w[xclip -selection clipboard] : ["wl-copy"]
      begin
        IO.popen(copy, "w", out: File::NULL) { |io| io.write(answer[:url]) } if answer[:url] && !answer[:message]
      rescue Errno::ENOENT
        warn "#{copy[0]} is not installed: the link was not copied"
      end
      note = answer[:url] && !answer[:message] ? "Link copied" : "Share"
      system("notify-send", "-a", "zchat", note, answer[:warning] || text, err: File::NULL) unless $stdout.tty?
    end
  end
  exit(answer[:error] ? 1 : 0)
end
