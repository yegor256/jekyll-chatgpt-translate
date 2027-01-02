# frozen_string_literal: true

# SPDX-FileCopyrightText: Copyright (c) 2023-2026 Yegor Bugayenko
# SPDX-License-Identifier: MIT

require 'tmpdir'
require 'webmock/minitest'
require 'jekyll'
require 'tempfile'
require_relative 'test__helper'
require_relative '../lib/jekyll-chatgpt-translate/generator'
require_relative '../lib/jekyll-chatgpt-translate/ping'

# Ping test.
# Author:: Yegor Bugayenko (yegor256@gmail.com)
# Copyright:: Copyright (c) 2023-2026 Yegor Bugayenko
# License:: MIT
class GptTranslate::PingTest < Minitest::Test
  def setup
    WebMock.disable_net_connect!
  end

  def test_when_exists
    stub_request(:any, 'https://www.yegor256.com/about-me.html').to_return(body: 'Hello!')
    site = GptTranslate::FakeSite.new({ 'url' => 'https://www.yegor256.com/' })
    ping = GptTranslate::Ping.new(site, '/about-me.html')
    refute_nil(ping.download)
  end

  def test_when_not_exists
    stub_request(:any, 'https://www.yegor256.com/absent.html').to_return(status: 404)
    site = GptTranslate::FakeSite.new({ 'url' => 'https://www.yegor256.com/' })
    ping = GptTranslate::Ping.new(site, '/absent.html')
    assert_nil(ping.download)
  end

  def test_wrong_address
    WebMock.allow_net_connect!
    site = GptTranslate::FakeSite.new({ 'url' => 'https://localhost:1/' })
    ping = GptTranslate::Ping.new(site, '/boom.html')
    assert_nil(ping.download)
  end

  def test_relative_path
    assert_raises(StandardError) do
      GptTranslate::Ping.new({}, '404.html')
    end
  end

  def test_when_url_is_nil
    site = GptTranslate::FakeSite.new({ 'url' => nil, 'baseurl' => '/project' })
    assert_nil(GptTranslate::Ping.new(site, '/hello-fr.html').download)
  end

  def test_with_baseurl
    stub = stub_request(:get, 'https://example.org/project/hello-fr.html').to_return(body: 'Bonjour!')
    site = GptTranslate::FakeSite.new({ 'url' => 'https://example.org', 'baseurl' => '/project' })
    path = +'/hello-fr.html'
    assert_equal('Bonjour!', GptTranslate::Ping.new(site, path).download)
    assert_equal('/hello-fr.html', path)
    assert_requested(stub)
  end

  def test_with_baseurl_trailing_slashes
    stub = stub_request(:get, 'https://example.org/project/hello-fr.html').to_return(body: 'Bonjour!')
    site = GptTranslate::FakeSite.new({ 'url' => 'https://example.org/', 'baseurl' => '/project/' })
    assert_equal('Bonjour!', GptTranslate::Ping.new(site, '/hello-fr.html').download)
    assert_requested(stub)
  end

  def test_with_baseurl_without_leading_slash
    stub = stub_request(:get, 'https://example.org/project/hello-fr.html').to_return(body: 'Bonjour!')
    %w[project project/].each do |baseurl|
      site = GptTranslate::FakeSite.new({ 'url' => 'https://example.org', 'baseurl' => baseurl })
      assert_equal('Bonjour!', GptTranslate::Ping.new(site, '/hello-fr.html').download)
    end
    assert_requested(stub, times: 2)
  end

  def test_with_nested_baseurl
    stub = stub_request(:get, 'https://example.org/a/b/hello-fr.html').to_return(body: 'Bonjour!')
    %w[/a/b /a/b/ a/b a/b/].each do |baseurl|
      site = GptTranslate::FakeSite.new({ 'url' => 'https://example.org', 'baseurl' => baseurl })
      assert_equal('Bonjour!', GptTranslate::Ping.new(site, '/hello-fr.html').download)
    end
    assert_requested(stub, times: 4)
  end

  def test_with_empty_or_slash_baseurl
    stub = stub_request(:get, 'https://example.org/hello-fr.html').to_return(body: 'Hello!')
    [nil, '', '/', '///'].each do |baseurl|
      site = GptTranslate::FakeSite.new({ 'url' => 'https://example.org', 'baseurl' => baseurl })
      assert_equal('Hello!', GptTranslate::Ping.new(site, '/hello-fr.html').download)
    end
    assert_requested(stub, times: 4)
  end

  def test_with_url_path_and_port
    stub1 = stub_request(:get, 'https://example.org/project/hello-fr.html').to_return(body: 'Bonjour!')
    site1 = GptTranslate::FakeSite.new({ 'url' => 'https://example.org/sub', 'baseurl' => '/project' })
    assert_equal('Bonjour!', GptTranslate::Ping.new(site1, '/hello-fr.html').download)
    assert_requested(stub1)
    stub2 = stub_request(:get, 'https://example.org:8080/project/hello-fr.html').to_return(body: 'Salut!')
    site2 = GptTranslate::FakeSite.new({ 'url' => 'https://example.org:8080/', 'baseurl' => '/project' })
    assert_equal('Salut!', GptTranslate::Ping.new(site2, '/hello-fr.html').download)
    assert_requested(stub2)
  end

  def test_with_duplicate_leading_slashes_in_path
    stub1 = stub_request(:get, 'https://example.org/project/hello-fr.html').to_return(body: 'Bonjour!')
    site1 = GptTranslate::FakeSite.new({ 'url' => 'https://example.org', 'baseurl' => '/project' })
    assert_equal('Bonjour!', GptTranslate::Ping.new(site1, '//hello-fr.html').download)
    assert_requested(stub1)
    stub2 = stub_request(:get, 'https://example.org/hello-fr.html').to_return(body: 'Hello!')
    site2 = GptTranslate::FakeSite.new({ 'url' => 'https://example.org' })
    assert_equal('Hello!', GptTranslate::Ping.new(site2, '//hello-fr.html').download)
    assert_requested(stub2)
  end

  def test_normalizes_extra_slashes_and_whitespace_in_baseurl
    stub1 = stub_request(:get, 'https://example.org/project/hello-fr.html').to_return(body: 'Bonjour!')
    site1 = GptTranslate::FakeSite.new({ 'url' => 'https://example.org', 'baseurl' => ' /project/ ' })
    assert_equal('Bonjour!', GptTranslate::Ping.new(site1, '/hello-fr.html').download)
    assert_requested(stub1)
    stub2 = stub_request(:get, 'https://example.org/a/b/hello-fr.html').to_return(body: 'Salut!')
    site2 = GptTranslate::FakeSite.new({ 'url' => 'https://example.org', 'baseurl' => '/a//b///' })
    assert_equal('Salut!', GptTranslate::Ping.new(site2, '/hello-fr.html').download)
    assert_requested(stub2)
  end

  def test_preserves_trailing_slash_in_permalink
    stub1 = stub_request(:get, 'https://example.org/project/').to_return(body: 'Index!')
    site1 = GptTranslate::FakeSite.new({ 'url' => 'https://example.org', 'baseurl' => '/project' })
    assert_equal('Index!', GptTranslate::Ping.new(site1, '/').download)
    assert_requested(stub1)
    stub2 = stub_request(:get, 'https://example.org/project/2023/hello-fr/').to_return(body: 'Post!')
    site2 = GptTranslate::FakeSite.new({ 'url' => 'https://example.org', 'baseurl' => '/project' })
    assert_equal('Post!', GptTranslate::Ping.new(site2, '/2023/hello-fr/').download)
    assert_requested(stub2)
  end

  def test_generator_keeps_local_output_path_without_baseurl
    Dir.mktmpdir do |home|
      post = File.join(home, '2023-01-01-hello.md')
      File.write(post, "---\ntitle: Hello\n---\n\nHello, world!")
      cache = File.join(home, '_chatgpt-translate')
      site = GptTranslate::FakeSite.new(
        {
          'url' => 'https://example.org',
          'baseurl' => '/project',
          'chatgpt-translate' => {
            'tmpdir' => cache,
            'version' => '',
            'api_key' => 'test-key',
            'targets' => [
              {
                'language' => 'fr',
                'permalink' => '/hello-fr.html'
              }
            ]
          }
        },
        [post]
      )
      stub = stub_request(:get, 'https://example.org/project/hello-fr.html').to_return(body: 'Bonjour!')
      GptTranslate::Generator.new.generate(site)
      assert_requested(stub)
      assert_equal(1, site.static_files.size)
      assert_equal('/hello-fr.html', site.static_files.first.link)
      assert_equal('/hello-fr.html', site.static_files.first.relative_path)
      assert_includes(
        File.read(File.join(cache, 'fr', '2023-01-01-hello-fr.md')),
        'permalink: "/hello-fr.html"'
      )
    end
  end
end
