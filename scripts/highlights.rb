# highlights.rb — collect every mention of you (and private messages) in a
# "highlights" buffer, optionally appending them to a log file.
#
# In the buffer: type "clear" to empty it, "go N" to jump to the Nth entry's
# channel, anything else lists the commands.

require "fileutils"

Zchat.register(name: "Highlights", version: "1.0", author: "zchat",
               description: "A buffer of mentions and private messages")

cfg = Zchat.config
cfg.declare(:privates, true, "Also collect private messages")
cfg.declare(:logfile, "", "Append to this file too (empty = don't; ~ is expanded)")
cfg.declare(:notify, false, "Send a desktop notification for each one")

entries = []

hl = Zchat.buffer("highlights") do |line, buf|
  case line.strip
  when "clear"
    entries.clear
    buf.clear
  when /\Ago (\d+)\z/
    e = entries[$1.to_i - 1]
    e ? Zchat.switch_to(e[:buffer], network: e[:network]) : buf.print("no entry #{$1}")
  else
    buf.print("commands: clear · go <n>")
  end
end

Zchat.on(:privmsg) do |ev|
  next if ev[:text].start_with?("\x01") && !ev[:text].start_with?("\x01ACTION")
  private = !ev[:target].start_with?("#", "&")
  next unless (private && cfg[:privates]) || Zchat.highlight?(ev[:text], from: ev[:from])

  where = private ? ev[:from] : ev[:target]
  entries << { network: ev[:network], buffer: where }
  text = ev[:text].delete_prefix("\x01ACTION ").delete_suffix("\x01")
  line = "#{entries.size}. #{ev[:network]}/#{where} <#{ev[:from]}> #{text}"
  hl.print(line)
  Zchat.notify("#{ev[:from]} in #{where}", text) if cfg[:notify]

  path = cfg[:logfile].to_s
  unless path.empty?
    path = File.expand_path(path)
    begin
      FileUtils.mkdir_p(File.dirname(path))
      File.open(path, "a") { |f| f.puts "#{Time.now.strftime('%F %T')} #{line}" }
    rescue SystemCallError => e
      Zchat.log("cannot write #{path}: #{e.message}", level: :warn)
    end
  end
  nil
end
