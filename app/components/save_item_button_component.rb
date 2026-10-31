# frozen_string_literal: true

class SaveItemButtonComponent < Ui::BaseComponent
  def initialize(viewer:, item:, saved:, region:)
    @viewer = viewer
    @item = item
    @saved = saved
    @region = region
  end

  # A class, not an id: the same item's button shows in the All, category and Saved panels.
  def self.target(item) = ActionView::RecordIdentifier.dom_id(item, :save)

  def render? = viewer.present?

  def call
    tag.span(class: class_names("save-item", self.class.target(item), "is-saved" => saved)) do
      render Ui::ButtonComponent.new(:ghost, size: :icon, icon: :heart,
             href: shop_item_save_path(item), method: saved ? :delete : :post, params: { region: region },
             aria: { label: saved ? "Unsave #{item.name}" : "Save #{item.name}", pressed: saved })
    end
  end

  private

  attr_reader :viewer, :item, :saved, :region
end
