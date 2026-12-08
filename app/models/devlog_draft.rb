# frozen_string_literal: true

class DevlogDraft < ApplicationRecord
  belongs_to :project

  validates :body, length: { maximum: Devlog::BODY_MAX }
  validates :link, length: { maximum: 2_000 }
end
