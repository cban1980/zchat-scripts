# frozen_string_literal: true

# Tests for the part of scripts/share.rb that runs outside zchat, with a small
# web server and stand-ins for the screen and the clipboard.
#
#   ruby tests/share_test.rb      (needs ImageMagick and ffmpeg)

require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "socket"
require "tmpdir"

Encoding.default_external = Encoding::UTF_8

class ShareTest < Minitest::Test
  SCRIPT = File.expand_path("../scripts/share.rb", __dir__)

  def setup
    @tmp = File.realpath(Dir.mktmpdir("share-test"))
    @bin = "#{@tmp}/bin"
    @www = "#{@tmp}/www"
    @pics = "#{@tmp}/pics"
    [@bin, @www, @pics].each { |d| Dir.mkdir(d) }
    @requests = []
    @posts = []
    @server = TCPServer.new("127.0.0.1", 0)
    @thread = Thread.new { loop { serve(@server.accept) } }
    @thread.report_on_exception = false
    configure
    tool "flameshot", 'echo "$*" >> "$T/mode"; [ -e "$T/cancel" ] && { echo aborted; exit 2; }; magick -size 30x20 xc:red png:-'
    tool "hyprctl", %q(echo '[{"id":4,"focused":true},{"id":0,"focused":false},{"id":2,"focused":false}]')
    tool "notify-send", "exit 0"
    tool "wl-copy", 'cat > "$T/copied"'
    tool "wl-paste", 'for a; do t=$a; done; if [ "$1" = --list-types ]; then cat "$T/types"; else cat "$T/clip"; fi'
    tool "gio", 'echo "gio: wrong password"; exit 2'
  end

  def teardown
    @thread.kill
    @server.close
    FileUtils.rm_rf(@tmp)
  end

  def serve(io)
    verb, path = io.gets.to_s.split
    @requests << path
    file = File.join(@www, path.to_s.split("?").first)
    length = 0
    until (line = io.gets.to_s.strip).empty?
      length = line.split.last.to_i if line.match?(/\Acontent-length:/i)
    end
    if verb == "POST" || verb == "DELETE"
      @posts << [verb, path, io.read(length)]
      status, body, token = @sites.fetch(path.split("/")[1], [503, ""])
      return io.write("HTTP/1.1 #{status} x\r\nContent-Length: #{body.bytesize}\r\n#{"X-Token: #{token}\r\n" if token}\r\n#{body}")
    end
    io.write(File.file?(file) ? "HTTP/1.1 200 OK\r\nContent-Length: #{File.size(file)}\r\n\r\n" : "HTTP/1.1 404 No\r\nContent-Length: 0\r\n\r\n")
    io.write(File.binread(file)) if verb == "GET" && File.file?(file)
  ensure
    io.close
  end

  def configure(**more)
    all = { folder: "#{@www}/u", url: "http://127.0.0.1:#{@server.addr[1]}/u/", screenshots: @pics, recordings: "/nope" }.merge(more)
    File.write("#{@tmp}/settings.json", JSON.generate(share: all, other: { folder: "/" }))
  end

  def tool(name, body)
    File.write("#{@bin}/#{name}", "#!/bin/sh\n#{body}\n")
    File.chmod(0o755, "#{@bin}/#{name}")
  end

  def share(*args, path: "#{@bin}:#{ENV["PATH"]}", hyprland: "x", wayland: "wayland-9", script: SCRIPT)
    env = { "PATH" => path, "WAYLAND_DISPLAY" => wayland, "HYPRLAND_INSTANCE_SIGNATURE" => hyprland, "T" => @tmp, "HOME" => @tmp, "XDG_STATE_HOME" => "#{@tmp}/state",
            "XDG_RUNTIME_DIR" => @tmp, "TMPDIR" => @tmp, "ZCHAT_SHARE_SETTINGS" => "#{@tmp}/settings.json", "ZCHAT_SHARE_JSON" => "1" }
    out, = Open3.capture2(env, "ruby", "--", script, *args)
    JSON.parse(out, symbolize_names: true)
  end

  def stored(answer) = "#{@www}/u/#{answer.fetch(:url).split("/").last}"

  def picture(name, *more)
    path = "#{@pics}/#{name}"
    system("magick", "-size", "40x20", "xc:blue", *more, path, exception: true)
    path
  end

  def test_screenshot
    a = share("shot")
    assert_match(%r{/u/[A-Za-z0-9]{12}\.png\z}, a[:url])
    assert_nil a[:warning]
    assert_equal "screenshot.png", a[:name]
    assert_equal 0o644, File.stat(stored(a)).mode & 0o777
    assert_equal "", File.read("#{@www}/u/index.html")
    share("shot", "screen", "0")
    share("shot", hyprland: nil)
    assert_equal ["screen --edit --number 2 --raw", "screen --number 2 --raw", "gui --raw"],
                 File.readlines("#{@tmp}/mode", chomp: true)
    assert_empty Dir["#{@tmp}/zchat-share-*"]
    # The check never asks for the plain link: that would put it in a cache.
    assert(@requests.all? { |r| r.include?("?") })
  end

  def test_without_flameshot
    %w[magick sh].each { |t| File.symlink(`sh -c "command -v #{t}"`.strip, "#{@bin}/#{t}") }
    File.symlink(RbConfig.ruby, "#{@bin}/ruby")
    File.delete("#{@bin}/flameshot")
    tool "slurp", 'echo "10,20 300x200"'
    tool "grim", 'echo "$2" > "$T/geometry"; magick -size 30x20 xc:red "png:$3"'
    assert_match(/\.png\z/, share("shot", path: @bin)[:url])
    assert_equal "10,20 300x200\n", File.read("#{@tmp}/geometry")
  end

  def test_cancelled_screenshot
    File.write("#{@tmp}/cancel", "")
    assert_equal({ cancelled: true }, share("shot"))
    assert_equal ["index.html"], Dir.children("#{@www}/u")
    assert_match(/area or screen/, share("shot", "nope")[:error])
  end

  def test_metadata_is_removed_and_the_picture_turned
    path = picture("photo one.jpg", "-orient", "RightTop", "-set", "comment", "SECRET-comment")
    exif = "MM\0*\0\0\0\b\0\2\1\x12\0\3\0\0\0\1\0\6\0\0\1\x0f\0\2\0\0\0\7\0\0\0\x26\0\0\0\0SECRET\0".b
    data = File.binread(path)
    app1 = "Exif\0\0".b + exif
    File.binwrite(path, data[0, 2] + "\xFF\xE1".b + [app1.size + 2].pack("n") + app1 + data[2..])
    before = File.binread(path)
    assert_includes before, "SECRET"
    a = share("file", path)
    refute_includes File.binread(stored(a)), "SECRET"
    assert_equal "20x40", `magick identify -format %wx%h #{stored(a)}`
    assert_equal before, File.binread(path)

    png = picture("p.png", "-set", "Author", "SECRET-author", "-set", "comment", "SECRET-comment")
    assert_includes File.binread(png), "SECRET"
    refute_includes File.binread(stored(share("file", png))), "SECRET"
  end

  def test_video_metadata
    path = "#{@pics}/v.mp4"
    system("ffmpeg", "-v", "error", "-f", "lavfi", "-i", "color=red:s=64x64:d=0.2", "-metadata", "title=SECRET", path, exception: true)
    assert_includes File.binread(path), "SECRET"
    a = share("last")
    assert_equal "v.mp4", a[:name]
    refute_includes File.binread(stored(a)), "SECRET"
  end

  def test_nothing_is_shared_when_metadata_stays
    path = "#{@pics}/broken.jpg"
    File.write(path, "not a picture")
    assert_match(/metadata can't be removed/, share("file", path)[:error])
    assert_equal ["index.html"], Dir.children("#{@www}/u")
    configure(strip_metadata: false)
    assert share("file", path)[:url]
  end

  def test_what_is_refused
    { ".env" => "a", "id_ed25519" => "a", "server.pem" => "a", "empty.txt" => "" }.each { |n, t| File.write("#{@pics}/#{n}", t) }
    File.symlink("#{@pics}/.env", "#{@pics}/innocent.txt")
    assert_match(/hidden or looks like a key/, share("file", "#{@pics}/.env")[:error])
    assert_match(/hidden or looks like a key/, share("file", "#{@pics}/innocent.txt")[:error])
    assert_match(/hidden or looks like a key/, share("file", "#{@pics}/id_ed25519")[:error])
    assert_match(/hidden or looks like a key/, share("file", "#{@pics}/server.pem")[:error])
    assert_match(/is empty/, share("file", "#{@pics}/empty.txt")[:error])
    assert_match(/is a folder/, share("file", @pics)[:error])
    assert_match(/no such file/, share("file", "#{@pics}/none")[:error])
    configure(max_mb: 0)
    File.write("#{@pics}/a.txt", "hello")
    assert_match(/the limit is 0 MB/, share("file", "#{@pics}/a.txt")[:error])
  end

  def test_names
    File.write("#{@pics}/Års rapport; $(x).pdf", "hello")
    File.write("#{@pics}/page.html", "<script>")
    assert_match(%r{/[A-Za-z0-9]{12}\.pdf\z}, share("file", "'~/pics/Års rapport; $(x).pdf'")[:url])
    assert_match(/\.txt\z/, share("file", "#{@pics}/page.html")[:url])
    configure(keep_names: true)
    assert_match(%r{/u/Ars-rapport-x-[A-Za-z0-9]{12}\.pdf\z}, share("file", "#{@pics}/Års rapport; $(x).pdf")[:url])
  end

  def test_clipboard
    system("magick", "-size", "5x5", "xc:red", "png:#{@tmp}/clip")
    File.write("#{@tmp}/types", "text/html\nimage/png\n")
    assert_match(/\.png\z/, share("clip")[:url])
    path = picture("a b.png")
    File.write("#{@tmp}/types", "image/png\ntext/uri-list\n")
    File.write("#{@tmp}/clip", "file://#{path.sub(" ", "%20")}\r\n")
    assert_equal "a b.png", share("clip")[:name]
    File.write("#{@tmp}/types", "text/plain\n")
    assert_match(/no picture or file/, share("clip")[:error])

    # On X11.
    File.write("#{@tmp}/types", "TARGETS\nimage/png\n")
    system("magick", "-size", "5x5", "xc:red", "png:#{@tmp}/clip")
    tool "wl-paste", "exit 1"
    tool "xclip", 'for a; do t=$a; done; if [ "$t" = TARGETS ]; then cat "$T/types"; else cat "$T/clip"; fi'
    assert_match(/\.png\z/, share("clip", wayland: nil)[:url])
  end

  def test_list_and_delete
    one = share("file", picture("one.png"))
    two = share("file", picture("two.png"))
    assert_equal %w[two.png one.png], share("list")[:items].map { |i| i[:name] }
    assert_equal "deleted one.png", share("delete", "2")[:message]
    refute File.exist?(stored(one))
    assert File.exist?(stored(two))
    assert_equal "deleted two.png", share("undo")[:message]
    assert_match(/no number 1/, share("undo")[:error])
    assert_match(/no number 0/, share("delete", "x")[:error])
  end

  def test_setup
    disk = "#{@tmp}/gvfs/smb-share:server=nas,share=data"
    FileUtils.mkdir_p(disk)
    File.symlink(@www, "#{disk}/www")
    configure(folder: "", url: "")
    base = "127.0.0.1:#{@server.addr[1]}"
    tool "zenity", <<~SH
      echo "$*" >> "$T/asked"
      case "$1" in
        --file-selection) echo "#{disk}/www";;
        --entry) [ -e "$T/again" ] && echo "http://#{base}/" || echo "http://#{base}/wrong";;
        --question) [ -e "$T/stop" ] && exit 1; touch "$T/again";;
      esac
    SH
    assert_equal({ folder: "smb://nas/data/www", url: "http://#{base}" }, share("setup"))
    assert_empty Dir.children(@www)
    asked = File.read("#{@tmp}/asked")
    assert_includes asked, "--filename=#{@tmp}/gvfs/"
    assert_includes asked, "wrong doesn't show that folder: the server says 404"
    File.delete("#{@tmp}/again")
    File.write("#{@tmp}/stop", "")
    assert_equal({ cancelled: true }, share("setup"))
  end

  ADDRESSES = { "basepic" => "https://basepic.com/api/v1/images", "pixelvault" => "https://api.pixelvault.dev/v1/images",
                "envs" => "https://envs.sh/", "tmpfiles" => "https://tmpfiles.org/api/v1/upload", "temp" => "https://temp.sh/upload" }.freeze

  # The script, with its public sites replaced by this test's server. Sites
  # without an answer here are down.
  def with_sites(**answers)
    @sites = answers.transform_keys(&:to_s)
    text = File.read(SCRIPT)
    ADDRESSES.each { |name, address| assert text.gsub!(%("#{address}"), %("http://127.0.0.1:#{@server.addr[1]}/#{name}/")) }
    File.write("#{@tmp}/share.rb", text)
    "#{@tmp}/share.rb"
  end

  BASEPIC = [201, '{"image_url":"https://basepic.com/Sf9/red.png","delete_key":"k1"}'].freeze
  VAULT = [201, '{"data":{"url":"https://img.pixelvault.dev/anonymous/anon_1.png","delete_token":"k2"}}'].freeze

  def test_fallback_when_the_folder_is_away
    script = with_sites(basepic: BASEPIC)
    photo = picture("secret-name.png")
    configure(folder: "#{@tmp}/unmounted/u")
    assert_match(/Is the disk mounted.*fallback/, share("file", photo, script: script)[:error])
    assert_empty @posts, "uploaded without being asked to"

    configure(folder: "#{@tmp}/unmounted/u", fallback: true)
    answer = share("file", photo, script: script)
    assert_equal "https://basepic.com/Sf9/red.png", answer[:url]
    assert_match(/disk mounted.*basepic.com: public.*undo/, answer[:warning])
    body = @posts.last[2]
    assert_includes body, "expires_in_days"
    assert_includes body, "\x89PNG".b
    refute_includes body, "secret-name"
    assert_equal "secret-name.png (on basepic.com)", share("list", script: script)[:items][0][:name]
    assert share("shot", script: script)[:url]

    # Deleting works without your own server.
    assert_equal "deleted screenshot.png from basepic.com", share("undo", script: script)[:message]
    assert_equal ["DELETE", "/basepic//Sf9"], @posts.last[0, 2]
    assert_empty share("list", script: script)[:items]
    share("file", photo, script: script)
    @sites = {}
    assert_match(/basepic.com didn't delete.*503/, share("undo", script: script)[:error])

    # What is gone from the site is gone from the list.
    history = "#{@tmp}/state/zchat-share/history.json"
    File.write(history, File.read(history).gsub(/"until": \d+/, '"until": 5'))
    assert_empty share("list", script: script)[:items]
  end

  def test_fallback_when_the_disk_server_is_gone
    closed = TCPServer.new("127.0.0.1", 0).then { |s| s.addr[1].tap { s.close } }
    script = with_sites(pixelvault: VAULT)
    FileUtils.mkdir_p("#{@tmp}/gvfs/smb-share:server=127.0.0.1:#{closed},share=data/www")
    configure(folder: "smb://127.0.0.1:#{closed}/data/www/u", fallback: true)
    answer = share("file", picture("a.png"), script: script)
    assert_equal "https://img.pixelvault.dev/anonymous/anon_1.png", answer[:url]
    assert_match(/127.0.0.1 doesn't answer/, answer[:warning])
    assert share("undo", script: script)[:message]
    assert_equal ["DELETE", "/pixelvault//anon_1"], @posts.last[0, 2]
  end

  def test_fallback_when_the_web_address_is_down
    script = with_sites(envs: [200, "https://envs.sh/abc.png\n", "k3"])
    configure(url: "http://127.0.0.1:#{@server.addr[1]}/nowhere", fallback: true)
    answer = share("file", picture("a.png"), script: script)
    assert_equal "https://envs.sh/abc.png", answer[:url]
    assert_match(/doesn't show the file: the server says 404/, answer[:warning])
    assert_equal ["index.html"], Dir.children("#{@www}/u")
    assert share("undo", script: script)[:message]
    assert_equal ["POST", "/envs/abc.png"], @posts.last[0, 2]
    assert_includes @posts.last[2], "k3"
  end

  def test_fallback_for_other_files
    script = with_sites(basepic: BASEPIC, tmpfiles: [200, '{"data":{"url":"https://tmpfiles.org/12/x.txt"}}'])
    configure(folder: "#{@tmp}/unmounted/u", fallback: true)
    File.write("#{@pics}/a.txt", "hello")
    answer = share("file", "#{@pics}/a.txt", script: script)
    assert_equal "https://tmpfiles.org/12/x.txt", answer[:url]
    assert_match(/can't be deleted earlier/, answer[:warning])
    assert_match(/can't delete it; it goes away/, share("undo", script: script)[:error])
    refute(@posts.any? { |post| post[1].start_with?("/basepic") }, "sent text to a picture site")
  end

  def test_no_public_site_takes_it
    script = with_sites(basepic: [200, '{"image_url":"https://evil.example/x"}'], envs: [200, "https://notenvs.sh/x"], temp: [429, ""])
    configure(folder: "#{@tmp}/unmounted/u", fallback: true)
    error = share("file", picture("a.png"), script: script)[:error]
    assert_match(/basepic.com: no link in its answer; pixelvault.dev: it says 503; envs.sh: no link.*temp.sh: it says 429/, error)
  end

  def test_setup_problems
    configure(folder: "")
    assert_match(/not set up yet/, share("shot")[:error])
    refute File.exist?("#{@tmp}/mode"), "asked for an area before saying so"
    configure(folder: "#{@tmp}/unmounted/u")
    assert_match(/Is the disk mounted/, share("shot")[:error])
    configure(folder: "smb://nas/data/www/u")
    assert_match(/can't connect to nas.*wrong password/, share("shot")[:error])
    FileUtils.mkdir_p("#{@tmp}/gvfs/smb-share:server=nas,share=data/www")
    assert_match(/link doesn't work: the server says 404/, share("shot")[:warning])
    # The same disk as the file picker names it; connected again when it's gone.
    configure(folder: "#{@tmp}/gvfs/smb-share:server=nas,share=data/www/u")
    assert share("shot")[:url]
    configure(folder: "#{@tmp}/gvfs/smb-share:server=off,share=data/www/u")
    assert_match(/can't connect to off/, share("shot")[:error])
    assert_equal 3, Dir.children("#{@tmp}/gvfs/smb-share:server=nas,share=data/www/u").size
  end
end
