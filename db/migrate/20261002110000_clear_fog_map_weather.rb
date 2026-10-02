class ClearFogMapWeather < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE settings SET map_weather = NULL WHERE map_weather = 'fog'"
  end

  def down
  end
end
