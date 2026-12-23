# ctcp_extras.rb — answer a few more CTCP requests and log who asked.
# Demonstrates Zchat.ctcp: return a String to reply, nil to stay quiet.

Zchat.register(name: "CTCP Extras", version: "1.0", author: "zchat",
               description: "Replies to FINGER, USERINFO, SOURCE and UPTIME")

cfg = Zchat.config
cfg.declare(:userinfo, "", "USERINFO reply (empty = don't answer)")
cfg.declare(:finger, "", "FINGER reply (empty = don't answer)")

started = Time.now

answers = {
  "USERINFO" => -> { cfg[:userinfo].empty? ? nil : cfg[:userinfo] },
  "FINGER" => -> { cfg[:finger].empty? ? nil : cfg[:finger] },
  "SOURCE" => -> { "https://github.com/cban1980/zchat" },
  "UPTIME" => lambda do
    s = (Time.now - started).to_i
    format("zchat up %dd %02dh %02dm", s / 86_400, s / 3600 % 24, s / 60 % 60)
  end
}

answers.each do |name, answer|
  Zchat.ctcp(name) do |_args, ev|
    Zchat.log("CTCP #{name} from #{ev[:from]} (#{ev[:network]})")
    answer.call
  end
end
