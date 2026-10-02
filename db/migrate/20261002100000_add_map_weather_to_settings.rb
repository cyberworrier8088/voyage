class AddMapWeatherToSettings < ActiveRecord::Migration[8.1]
  def change
    add_column :settings, :map_weather, :string
  end
end
