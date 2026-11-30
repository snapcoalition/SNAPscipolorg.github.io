# Local-development shortcut that skips the two heaviest Stance on Science outputs:
# the ~2,000 generated candidate pages (stance_candidate_pages.rb) and the
# responses.json search feed. Together they are about half of everything the
# site renders, so leaving them out makes `jekyll serve` rebuilds much faster.
#
# Off unless `stance_lite_build: true` is set, which only _config_dev.yml does.
# deploy.sh layers that file on for local serving; the GitHub Actions builds
# never load it, so the deployed site always includes both outputs.
#
# While it is on, candidate-name links 404 and the Stance search page has no
# data. Validation (stance_tag_validator.rb) still runs on every response.
module StanceLiteBuild
  CONFIG_KEY = "stance_lite_build".freeze
  RESPONSES_FEED = "_initiatives/stance/responses.json".freeze

  def self.enabled?(site)
    site.config[CONFIG_KEY] == true
  end
end

Jekyll::Hooks.register :site, :post_read do |site|
  next unless StanceLiteBuild.enabled?(site)

  site.collections["initiatives"]&.docs&.reject! do |doc|
    doc.relative_path == StanceLiteBuild::RESPONSES_FEED
  end

  Jekyll.logger.warn "Stance lite build:",
                     "skipping candidate pages and responses.json (run `bash deploy.sh --full` to include them)"
end
