# frozen_string_literal: true

# SPDX-FileCopyrightText: Copyright (c) 2023-2026 Yegor Bugayenko
# SPDX-License-Identifier: MIT

require 'elapsed'
require 'fileutils'
require 'jekyll'
require 'json'
require 'pathname'
require_relative 'chatgpt'
require_relative 'permalink'
require_relative 'ping'
require_relative 'plain'
require_relative 'version'

# Pages generator.
# Author:: Yegor Bugayenko (yegor256@gmail.com)
# Copyright:: Copyright (c) 2023-2026 Yegor Bugayenko
# License:: MIT
class GptTranslate::Generator < Jekyll::Generator
  safe true
  priority :lowest

  def self.exclude(site)
    return unless site.respond_to?(:exclude)
    config = site.config['chatgpt-translate']
    return unless config.is_a?(Hash)
    relative, resolved, = resolve_tmpdir(config['tmpdir'] || '_chatgpt-translate', site.source)
    return if relative.nil? || relative == '.' || relative.start_with?('../')
    excludes = Array(site.exclude)
    if site.exclude.equal?(excludes) && !excludes.frozen?
      excludes << relative unless excludes.include?(relative)
      site.config['exclude'] = excludes unless site.config['exclude'].equal?(excludes)
    else
      site.exclude = excludes | [relative]
      site.config['exclude'] = site.exclude
    end
    FileUtils.mkdir_p(resolved.to_s) if site.config['watch'] && !ARGV.include?('--offline') && !File.exist?(resolved)
  end

  def self.resolve_tmpdir(home, source)
    return [nil, Pathname.new(home).cleanpath, home] if source.empty?
    base = Pathname.new(File.expand_path(source))
    resolved = Pathname.new(home).absolute? ? Pathname.new(home).cleanpath : base.join(home).cleanpath
    relative = resolved.relative_path_from(base).to_s
    [relative, resolved, relative]
  rescue ArgumentError
    [nil, resolved, home]
  end

  # Main plugin action, called by Jekyll-core
  def generate(site)
    if ARGV.include?('--offline')
      Jekyll.logger.info("jekyll-chatgpt-translate #{GptTranslate::VERSION} skipped, due to the --offline option")
      return
    end
    Jekyll.logger.info("jekyll-chatgpt-translate #{GptTranslate::VERSION} starts (no --offline option)...")
    self.class.exclude(site)
    config ||= site.config['chatgpt-translate'] || {}
    home = config['tmpdir'] || '_chatgpt-translate'
    _, resolved, page_home = self.class.resolve_tmpdir(home, site.source)
    key = api_key(config)
    if key.nil?
      Jekyll.logger.info('jekyll-chatgpt-translate requires OPENAI_API_KEY environment variable')
      return
    end
    layout = config['layout'] || 'translated'
    version = config['version'] || GptTranslate::VERSION
    threshold = config['threshold'] || 1024
    min_chars = config['min_chars'] || 128
    translated = 0
    copied = 0
    model = config['model'] || 'gpt-3.5-turbo'
    marker = "Translated by ChatGPT #{model}#{"/#{version}" unless version.empty?}"
    elapsed(Jekyll.logger) do
      site.posts.docs.shuffle.each_with_index do |doc, pos|
        plain = GptTranslate::Plain.new(doc.content).to_s
        page = doc['layout']
        config['targets'].each do |target|
          link = GptTranslate::Permalink.new(doc, target['permalink']).to_path
          lang = target['language']
          raise 'Language must be defined for each target' if lang.nil?
          only = target['only']
          if !only.nil? && page != only
            Jekyll.logger.debug("Not translating #{link.inspect}, b/c 'only' set to '#{only}'")
            next
          end
          path = File.join(page_home, lang, doc.basename.gsub(/\.md$/, "-#{lang}.md"))
          output = resolved.join(lang, File.basename(path)).to_s
          FileUtils.mkdir_p(File.dirname(output))
          File.write(
            output,
            [
              '---',
              "layout: #{target['layout'] || layout}",
              "title: #{doc['title'].to_json}",
              "description: #{doc['description'].to_json}",
              "permalink: #{link.to_json}",
              'chatgpt-translate:',
              "  original-url: #{doc.url.to_json}",
              "  language: #{lang.to_json}",
              "  model: #{model.to_json}",
              '---'
            ].join("\n")
          )
          html = config['no_download'].nil? ? GptTranslate::Ping.new(site, link).download : nil
          needed = false
          added = false
          if html.nil?
            Jekyll.logger.info("The page is absent, need to translate #{link.inspect}")
            needed = true
          else
            copied += 1
            site.static_files << DownloadedFile.new(site, link, html)
            added = true
            if version.empty?
              Jekyll.logger.info("Re-translation not required, since version is empty: #{link.inspect}")
            elsif html.include?(marker)
              Jekyll.logger.info("The page exists at #{link.inspect} (#{html.split.count} words)")
            else
              Jekyll.logger.info("Re-translation required for #{link.inspect}")
              needed = true
            end
          end
          if translated >= threshold
            Jekyll.logger.info("Page ##{pos} is ignored, we are over the threshold of #{threshold}: #{link}")
          elsif needed
            elapsed(Jekyll.logger) do
              gpt = GptTranslate::ChatGPT.new(
                key,
                model,
                target['source'] || config['source'] || 'en',
                lang
              )
              foreign = gpt.translate(
                plain,
                min: min_chars,
                window_length: (config['window_length'] || '2048').to_i
              )
              File.write(
                output,
                [
                  '',
                  foreign,
                  '',
                  "#{marker} on #{Time.now.strftime('%Y-%m-%d at %H:%M')}\n{: .jekyll-chatgpt-translate}"
                ].join("\n"),
                mode: 'a+'
              )
              site.pages << Jekyll::Page.new(site, site.source, File.dirname(path), File.basename(path))
              site.static_files.delete_if { |f| f.is_a?(DownloadedFile) && f.link == link }
              added = true
              translated += 1
              throw :"Translated via ChatGPT #{path} (#{File.size(output)} bytes)"
            end
          end
          next unless added
          doc.data['chatgpt-translate'] ||= {}
          doc.data['chatgpt-translate']['model'] ||= model
          doc.data['chatgpt-translate']['urls'] ||= {}
          doc.data['chatgpt-translate']['urls'][lang] = link
        end
      end
      throw :"#{translated} page(s) translated and #{copied} page(s) copied"
    end
  end

  # The file we just downloaded.
  class DownloadedFile < Jekyll::StaticFile
    attr_reader :link

    def initialize(site, link, html)
      super(site, site.dest, '', link)
      @html = html
      @link = link
    end

    # rubocop:disable-next Naming/PredicateMethod
    def write(_dest)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, @html)
      Jekyll.logger.info("Saved #{@html.split.count} words to #{path.inspect}")
      true
    end
  end

  private

  # Try to find the KEY, either in the environment, a file, etc.
  # If not found, return NIL.
  def api_key(config)
    file = config['api_key_file']
    key = if file.nil?
      k = ENV.fetch('OPENAI_API_KEY', nil)
      Jekyll.logger.info('The key is found in the OPENAI_API_KEY env variable') unless k.nil?
      k
    elsif File.exist?(file)
      k = File.read(file).strip
      Jekyll.logger.info("The OpenAI API key taken from the file: #{file.inspect} (#{k.length} chars)")
      k
    else
      Jekyll.logger.info("The file with the OpenAI API key is not found: #{file.inspect}")
      nil
    end
    if key.nil? && config['api_key']
      Jekyll.logger.info("The OpenAI API key is found in 'api_key' of _config.yml")
      key = config['api_key']
    end
    if key.nil? && Jekyll.env == 'development'
      Jekyll.logger.info("OPENAI_API_KEY environment variable is not set, \
the `api_key_file` option is not specified in the _config.yml, and \
we are in development mode, that's why no actual translation will happen, \
but .md pages will be generated")
      key = ''
    end
    key
  end
end

Jekyll::Hooks.register(:site, :after_init) do |site|
  GptTranslate::Generator.exclude(site)
end
