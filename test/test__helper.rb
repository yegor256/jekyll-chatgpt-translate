# frozen_string_literal: true

# SPDX-FileCopyrightText: Copyright (c) 2023-2026 Yegor Bugayenko
# SPDX-License-Identifier: MIT

$stdout.sync = true

require 'coverage'
require 'simplecov'
require 'simplecov-cobertura'
unless Coverage.running?
  SimpleCov.command_name('test')
  SimpleCov.formatter = SimpleCov::Formatter::MultiFormatter.new(
    [
      SimpleCov::Formatter::HTMLFormatter,
      SimpleCov::Formatter::CoberturaFormatter
    ]
  )
  SimpleCov.minimum_coverage 85
  SimpleCov.minimum_coverage_by_file 80
  SimpleCov.start do
    add_filter 'test/'
    add_filter 'vendor/'
    add_filter 'target/'
    track_files 'lib/**/*.rb'
    track_files '*.rb'
  end
end

require 'minitest/reporters'
Minitest::Reporters.use! [Minitest::Reporters::SpecReporter.new]
Minitest.load :minitest_reporter

require 'minitest/autorun'

require 'jekyll'
Jekyll.logger.adjust_verbosity(verbose: false)

# The module we are in.
module GptTranslate; end

# Fake.
# Author:: Yegor Bugayenko (yegor256@gmail.com)
# Copyright:: Copyright (c) 2023-2026 Yegor Bugayenko
# License:: MIT
class GptTranslate::FakeSite
  attr_reader :config, :pages, :static_files

  def initialize(config, docs = [])
    @config = config
    @docs = docs
    @pages = []
    @static_files = []
  end

  def posts
    GptTranslate::FakePosts.new(@docs)
  end

  def permalink_style
    ''
  end

  def frontmatter_defaults
    Jekyll::FrontmatterDefaults.new(self)
  end

  def converters
    [Jekyll::Converters::Markdown.new({ 'markdown_ext' => 'md' })]
  end

  def source
    ''
  end

  def file_read_opts
    {}
  end

  def dest
    return '' if @docs.empty?
    File.dirname(@docs[0])
  end

  def in_theme_dir(base, *paths)
    paths.empty? ? base : File.join(base, *paths)
  end

  def in_dest_dir(*paths)
    paths[0].dup
  end
end

# Fake.
# Author:: Yegor Bugayenko (yegor256@gmail.com)
# Copyright:: Copyright (c) 2023-2026 Yegor Bugayenko
# License:: MIT
class GptTranslate::FakeDocument
  attr_reader :data

  def initialize(path)
    @path = path
    @data = { 'date' => Time.now, 'title' => 'Hello!' }
    parse_front_matter(path) if File.exist?(path)
  end

  def content
    'Hello, world!'
  end

  def []=(key, value)
    @data[key] = value
  end

  def [](key)
    @data[key] || ''
  end

  def relative_path
    @path
  end

  def url
    '2023-01-01-hello.html'
  end

  def basename
    '2023-01-01-hello.md'
  end

  private

  # Take the front matter from the file, if it exists.
  def parse_front_matter(path)
    match = File.read(path).match(/\A---\r?\n(.*?)\r?\n---/m)
    return if match.nil?
    match[1].split("\n").each do |line|
      pair = line.split(':', 2)
      @data[pair[0].strip] = pair[1].strip if pair.size == 2
    end
  end
end

# Fake.
# Author:: Yegor Bugayenko (yegor256@gmail.com)
# Copyright:: Copyright (c) 2023-2026 Yegor Bugayenko
# License:: MIT
class GptTranslate::FakePosts
  attr_reader :config

  def initialize(docs)
    @docs = docs
  end

  def docs
    @docs.map { |d| GptTranslate::FakeDocument.new(d) }
  end
end
