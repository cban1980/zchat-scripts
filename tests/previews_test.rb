# frozen_string_literal: true

# Checks the list in scripts/previews.rb. Nothing is fetched.
#
#   ruby tests/previews_test.rb

require "minitest/autorun"
load File.expand_path("../scripts/previews.rb", __dir__)

class PreviewsTest < Minitest::Test
  OPTIONS = %i[links ask after title author picture pictures video].freeze

  def test_every_site_is_described_properly
    PREVIEW_SITES.each do |name, site|
      assert_empty site.keys - OPTIONS, name
      refute_empty site[:links], name
      site[:links].each { |l| assert_match(%r{\A(\*\.)?[a-z0-9-]+(\.[a-z0-9-]+)+/\S+\z}, l, name) }
      Array(site[:pictures]).each { |d| assert_match(/\A[a-z0-9-]+(\.[a-z0-9-]+)+\z/, d, name) }
      asks = [site[:ask], *Array(site[:picture]).grep(%r{://})].grep(String)
      asks.each do |a|
        assert a.start_with?("https://"), "#{name}: #{a}"
        assert_match(/\{(link|\d)\}/, a, name)
      end
      assert site[:picture], "#{name}: nothing to show" if site[:ask] == false
    end
  end

  def test_no_link_belongs_to_two_sites
    links = PREVIEW_SITES.values.flat_map { |s| s[:links] }
    assert_equal links.uniq, links
  end
end
