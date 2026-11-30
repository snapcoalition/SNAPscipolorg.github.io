# Precomputes the lookups and groupings the Stance on Science templates need, once
# per build, so Liquid does not redo them on every page.
#
# The state pages used to filter and group their responses in Liquid: two
# tags-by-every-row loops for the topic view, a question lookup per response, three
# group_by_exp passes, and a `where` per candidate per question. Jekyll's `where`
# hashes its whole input array on every call, and its per-row property cache hashes
# each row, long answer text included, so those calls were a large share of the
# build. Doing the same work once in Ruby removes it.
#
# Exposed to templates as site.data.stance_views.states[<state>], one entry per
# _data/stance_responses/<state>.yml:
#
#   present_tags      every tag on a question that some response answers
#   questions_by_ref  keyed by a response row's `question` value:
#                       question  the linked question (nil if none)
#                       number    its 1-based position in the state's list (0 if none)
#                       tags      its tags, always a list
#   candidate_groups  race => candidates for the "group by candidate" view
#   compare_groups    race => candidates for the compare view
#                     Each candidate: name (the sort key), items (their rows, in
#                     YAML order), size, and answers (for each question in order,
#                     the row answering it, or nil).
#   topics            [{tag, responses}] for each tag in stance_filters.tags that at
#                     least one response carries, in that order
#
# Each lookup reproduces the Liquid it replaced (`where`, `group_by_exp`,
# `contains`, and the templates' scalar-or-list tag normalization), and sorting
# stays in the templates, so the rendered pages are unchanged.
#
# This is a generator rather than a :post_read hook so it runs after
# stance_tag_validator.rb has rejected malformed data.
module StanceViews
  DATA_KEY = "stance_views".freeze

  # The templates turn a single tag string into a list by splitting on a marker
  # that never occurs, so "Tag" becomes ["Tag"] and nil becomes [].
  NO_SPLIT = "|||NONE|||".freeze

  # The group_by_exp keys the two views used. The candidate view also splits on
  # party; the compare view does not.
  CANDIDATE_KEY_FIELDS = %w[candidate_last_name candidate_first_name district party county_race].freeze
  COMPARE_KEY_FIELDS = %w[candidate_last_name candidate_first_name district county_race].freeze

  class Generator < Jekyll::Generator
    safe true

    def generate(site)
      responses = site.data["stance_responses"] || {}
      questions = site.data["stance_questions"] || {}
      tags = Array((site.data["stance_filters"] || {})["tags"])

      states = {}
      responses.each do |state, rows|
        next if state == "_blank"

        states[state] = StanceViews.state_view(Array(rows), Array(questions[state]), tags)
      end
      site.data[DATA_KEY] = { "states" => states }
    end
  end

  def self.state_view(rows, questions, tags)
    questions_by_ref = {}
    rows.each do |row|
      ref = row["question"]
      next if questions_by_ref.key?(ref)

      # `questions | where: "id", ref | first`, and the templates' loop that
      # finds the Q number with `q.id == ref`.
      question = questions.find { |q| where_match?(q["id"], ref) }
      index = questions.index { |q| q["id"] == ref }
      questions_by_ref[ref] = {
        "question" => question,
        "number"   => index ? index + 1 : 0,
        "tags"     => tag_list(question),
      }
    end
    row_tags = ->(row) { questions_by_ref[row["question"]]["tags"] }

    # `responses | where: "race", race` for every race present, in first-seen order.
    in_race = rows.map { |row| row["race"] }.uniq.to_h do |race|
      [race, rows.select { |row| where_match?(row["race"], race) }]
    end

    topics = tags.filter_map do |tag|
      matching = rows.select { |row| row_tags.call(row).include?(tag) }
      { "tag" => tag, "responses" => matching } unless matching.empty?
    end

    {
      "present_tags"     => rows.flat_map(&row_tags).uniq,
      "questions_by_ref" => questions_by_ref,
      "candidate_groups" => in_race.transform_values { |race_rows| groups(race_rows, questions, CANDIDATE_KEY_FIELDS) },
      "compare_groups"   => in_race.transform_values { |race_rows| groups(race_rows, questions, COMPARE_KEY_FIELDS) },
      "topics"           => topics,
    }
  end

  # `group_by_exp` on `a | append: '|||' | append: b ...`, which stringifies each
  # field (nil becomes ""), plus each candidate's answer to every question.
  def self.groups(rows, questions, key_fields)
    rows.group_by { |row| key_fields.map { |field| row[field].to_s }.join("|||") }.map do |name, items|
      {
        "name"    => name,
        "items"   => items,
        "size"    => items.size,
        "answers" => questions.map { |q| items.find { |item| where_match?(item["question"], q["id"]) } },
      }
    end
  end

  # `{% if q.tag.first %}q.tag{% else %}q.tag | split: "|||NONE|||"{% endif %}`
  def self.tag_list(question)
    tag = question.is_a?(Hash) ? question["tag"] : nil
    tag.respond_to?(:first) && tag.first ? tag : tag.to_s.split(NO_SPLIT)
  end

  # The comparison Jekyll's `where` filter makes
  # (Jekyll::Filters#compare_property_vs_target).
  def self.where_match?(property, target)
    return property.nil? if target.nil?

    target = target.to_s
    return property == target if property.is_a?(String)

    Array(property).any? { |prop| prop.to_s == target }
  end
end
