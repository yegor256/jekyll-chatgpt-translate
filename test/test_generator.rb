# frozen_string_literal: true

# SPDX-FileCopyrightText: Copyright (c) 2023-2026 Yegor Bugayenko
# SPDX-License-Identifier: MIT

require 'English'
require 'fileutils'
require 'jekyll/watcher'
require 'tmpdir'
require 'webmock/minitest'
require_relative 'test__helper'
require_relative '../lib/jekyll-chatgpt-translate/generator'

# Generator test.
# Author:: Yegor Bugayenko (yegor256@gmail.com)
# Copyright:: Copyright (c) 2023-2026 Yegor Bugayenko
# License:: MIT
class GptTranslate::GeneratorTest < Minitest::Test
  def test_simple_scenario
    Dir.mktmpdir do |home|
      post = File.join(home, '2023-01-01-hello.md')
      File.write(post, "---\ntitle: Hello\n---\n\nHello, world!")
      site = GptTranslate::FakeSite.new(
        {
          'url' => 'https://www.yegor256.com/',
          'chatgpt-translate' => {
            'targets' => [
              {
                'language' => 'zh',
                'layout' => 'chinese',
                'permalink' => ':slug.html'
              }
            ]
          }
        },
        [post]
      )
      gen = GptTranslate::Generator.new
      stub_request(:get, 'https://www.yegor256.com/.html').to_return(body: '')
      gen.generate(site)
      assert_equal(1, site.pages.count)
    end
  end

  def test_threshold_stops
    Dir.mktmpdir do |home|
      post = File.join(home, '2023-01-01-hello.md')
      File.write(post, "---\ntitle: Hello\n---\n\nHello, world!")
      site = GptTranslate::FakeSite.new(
        {
          'chatgpt-translate' => {
            'threshold' => 1,
            'targets' => [
              {
                'language' => 'zh',
                'permalink' => ':slug.html'
              },
              {
                'language' => 'fr',
                'permalink' => ':year/:slug.html'
              }
            ]
          }
        },
        [post, post]
      )
      gen = GptTranslate::Generator.new
      stub_request(:get, 'https://www.yegor256.com/.html').to_return(body: '')
      gen.generate(site)
      assert_equal(1, site.pages.count)
    end
  end

  def test_configured_layout_is_not_overwritten_by_post_layout
    Dir.mktmpdir do |home|
      post = File.join(home, '2023-01-01-hello.md')
      File.write(post, "---\ntitle: Hello\nlayout: post\n---\n\nHello, world!")
      site = GptTranslate::FakeSite.new(
        {
          'chatgpt-translate' => {
            'tmpdir' => home,
            'layout' => 'translated',
            'targets' => [
              {
                'language' => 'fr',
                'permalink' => ':slug.html'
              }
            ]
          }
        },
        [post]
      )
      gen = GptTranslate::Generator.new
      stub_request(:get, 'https://www.yegor256.com/.html').to_return(body: '')
      gen.generate(site)
      front = File.read(File.join(home, 'fr', '2023-01-01-hello-fr.md'))
      assert_includes(front, 'layout: translated', "Front matter: #{front}")
      refute_includes(front, 'layout: post', "Front matter: #{front}")
    end
  end

  def test_target_layout_wins_over_configured_one
    Dir.mktmpdir do |home|
      post = File.join(home, '2023-01-01-hello.md')
      File.write(post, "---\ntitle: Hello\nlayout: post\n---\n\nHello, world!")
      site = GptTranslate::FakeSite.new(
        {
          'chatgpt-translate' => {
            'tmpdir' => home,
            'layout' => 'translated',
            'targets' => [
              {
                'language' => 'zh',
                'layout' => 'chinese',
                'permalink' => ':slug.html'
              }
            ]
          }
        },
        [post]
      )
      gen = GptTranslate::Generator.new
      stub_request(:get, 'https://www.yegor256.com/.html').to_return(body: '')
      gen.generate(site)
      front = File.read(File.join(home, 'zh', '2023-01-01-hello-zh.md'))
      assert_includes(front, 'layout: chinese', "Front matter: #{front}")
    end
  end

  def test_default_layout_when_not_configured
    Dir.mktmpdir do |home|
      post = File.join(home, '2023-01-01-hello.md')
      File.write(post, "---\ntitle: Hello\nlayout: post\n---\n\nHello, world!")
      site = GptTranslate::FakeSite.new(
        {
          'chatgpt-translate' => {
            'tmpdir' => home,
            'targets' => [
              {
                'language' => 'fr',
                'permalink' => ':slug.html'
              }
            ]
          }
        },
        [post]
      )
      gen = GptTranslate::Generator.new
      stub_request(:get, 'https://www.yegor256.com/.html').to_return(body: '')
      gen.generate(site)
      front = File.read(File.join(home, 'fr', '2023-01-01-hello-fr.md'))
      assert_includes(front, 'layout: translated', "Front matter: #{front}")
    end
  end

  def test_fails_when_language_is_omitted_in_target
    Dir.mktmpdir do |home|
      post = File.join(home, '2023-01-01-hello.md')
      File.write(post, "---\ntitle: Hello\n---\n\nHello, world!")
      site = GptTranslate::FakeSite.new(
        {
          'chatgpt-translate' => {
            'targets' => [
              {
                'permalink' => ':year-:month-:day-:slug-french.html'
              }
            ]
          }
        },
        [post]
      )
      gen = GptTranslate::Generator.new
      error = assert_raises(RuntimeError) { gen.generate(site) }
      assert_equal('Language must be defined for each target', error.message)
    end
  end

  def test_only_filter_uses_post_layout
    Dir.mktmpdir do |home|
      post = File.join(home, '2023-01-01-hello.md')
      File.write(post, "---\ntitle: Hello\nlayout: post\n---\n\nHello, world!")
      site = GptTranslate::FakeSite.new(
        {
          'chatgpt-translate' => {
            'tmpdir' => home,
            'targets' => [
              {
                'language' => 'fr',
                'only' => 'post',
                'permalink' => ':slug.html'
              },
              {
                'language' => 'de',
                'only' => 'page',
                'permalink' => ':slug.html'
              }
            ]
          }
        },
        [post]
      )
      gen = GptTranslate::Generator.new
      stub_request(:get, 'https://www.yegor256.com/.html').to_return(body: '')
      gen.generate(site)
      assert_path_exists(File.join(home, 'fr', '2023-01-01-hello-fr.md'))
      refute_path_exists(File.join(home, 'de', '2023-01-01-hello-de.md'))
    end
  end

  def test_writes_generated_page_into_site_source
    Dir.mktmpdir do |home|
      yaml = <<~YAML
        strict_front_matter: true
        plugins: [jekyll-chatgpt-translate]
        chatgpt-translate:
          api_key: unused
          no_download: true
          source: en
          targets: [{ language: en, permalink: /copy.html }]
      YAML
      src = GptTranslate::SourceBuildTest.build_site(home, yaml)
      assert_path_exists(File.join(src, '_chatgpt-translate', 'en', '2024-01-01-hello-en.md'))
      assert_includes(File.read(File.join(home, '_site', 'copy.html')), 'Hello, world!')
    end
  end
end

# Subdirectory source build, exclusion, and path-resolution tests.
# Author:: Yegor Bugayenko (yegor256@gmail.com)
# Copyright:: Copyright (c) 2023-2026 Yegor Bugayenko
# License:: MIT
class GptTranslate::SourceBuildTest < Minitest::Test
  def test_custom_relative_tmpdir_does_not_revive_deleted_post
    Dir.mktmpdir do |home|
      src = build_site(home, <<~YAML)
        strict_front_matter: true
        plugins:
          - jekyll-chatgpt-translate
        chatgpt-translate:
          tmpdir: translations
          api_key: unused
          no_download: true
          source: en
          targets:
            - language: en
              permalink: /copy.html
      YAML
      copy = File.join(home, '_site', 'copy.html')
      assert_path_exists(copy)
      assert_includes(File.read(copy), 'Hello, world!')
      File.delete(File.join(src, '_posts', '2024-01-01-hello.md'))
      opts = Jekyll.configuration('source' => src, 'destination' => File.join(home, '_site'), 'watch' => true)
      site = Jekyll::Site.new(opts)
      assert_includes(site.exclude, 'translations')
      assert_includes(Jekyll::Watcher.send(:listen_ignore_paths, opts), %r{^translations/})
      site.process
      refute_path_exists(copy)
    end
  end

  def test_excludes_default_tmpdir_from_watcher_before_build
    Dir.mktmpdir do |home|
      src = File.join(home, 'site')
      FileUtils.mkdir_p(File.join(src, '_posts'))
      File.write(File.join(src, '_config.yml'), <<~YAML)
        plugins:
          - jekyll-chatgpt-translate
        chatgpt-translate:
          api_key: unused
          no_download: true
          source: en
          targets:
            - language: en
              permalink: /copy.html
      YAML
      Dir.chdir(home) do
        opts = Jekyll.configuration('source' => 'site', 'destination' => File.join(home, '_site'), 'watch' => true)
        site = Jekyll::Site.new(opts)
        ignores = Jekyll::Watcher.send(:listen_ignore_paths, opts)
        assert_includes(site.exclude, '_chatgpt-translate')
        assert(ignores.any? { |pattern| pattern.match?('_chatgpt-translate/en/2024-01-01-hello-en.md') })
        refute(ignores.any? { |pattern| pattern.match?('_posts/2024-01-01-hello.md') })
      end
    end
  end

  def test_keeps_leading_tilde_tmpdir_relative_to_site_source
    Dir.mktmpdir do |home|
      fake_home = File.join(home, 'fake_home')
      FileUtils.mkdir_p(fake_home)
      previous = Dir.home
      ENV['HOME'] = fake_home
      begin
        src = build_site(home, <<~YAML)
          strict_front_matter: true
          plugins:
            - jekyll-chatgpt-translate
          chatgpt-translate:
            tmpdir: "~/translations"
            api_key: unused
            no_download: true
            source: en
            targets:
              - language: en
                permalink: /copy.html
        YAML
        opts = Jekyll.configuration('source' => src, 'destination' => File.join(home, '_site'), 'watch' => true)
        site = Jekyll::Site.new(opts)
        assert_path_exists(File.join(src, '~', 'translations', 'en', '2024-01-01-hello-en.md'))
        refute_path_exists(File.join(fake_home, 'translations'))
        assert_includes(File.read(File.join(home, '_site', 'copy.html')), 'Hello, world!')
        assert_includes(site.exclude, '~/translations')
        assert_includes(Jekyll::Watcher.send(:listen_ignore_paths, opts), %r{^~/translations/})
      ensure
        ENV['HOME'] = previous
      end
    end
  end

  def test_does_not_exclude_source_root_or_outside_tmpdir
    Dir.mktmpdir do |home|
      src = File.join(home, 'site')
      FileUtils.mkdir_p(src)
      opts = Jekyll.configuration(
        'source' => src,
        'destination' => File.join(home, '_site'),
        'chatgpt-translate' => { 'tmpdir' => '.' }
      )
      site = Jekyll::Site.new(opts)
      refute_includes(site.exclude, '.')
      refute_path_exists(File.join(src, '_chatgpt-translate'))
    end
  end

  def self.build_site(home, config)
    src = File.join(home, 'site')
    FileUtils.mkdir_p([File.join(src, '_posts'), File.join(src, '_layouts')])
    File.write(File.join(src, '_layouts', 'translated.html'), '{{ content }}')
    File.write(File.join(src, '_posts', '2024-01-01-hello.md'), "---\ntitle: Hello\n---\n\nHello, world!")
    File.write(File.join(src, '_config.yml'), config)
    cwd = Dir.pwd
    Dir.chdir(home)
    opts = Jekyll.configuration('source' => 'site', 'destination' => File.join(home, '_site'))
    Jekyll::Site.new(opts).process
    src
  ensure
    Dir.chdir(cwd) if cwd
  end

  private

  def build_site(home, config)
    self.class.build_site(home, config)
  end
end
