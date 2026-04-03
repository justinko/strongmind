class CreatePushEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :actors do |t|
      t.bigint :github_id, null: false
      t.string :login, null: false
      t.jsonb :raw_payload, null: false, default: {}

      t.timestamps
    end

    add_index :actors, :github_id, unique: true

    create_table :repositories do |t|
      t.bigint :github_id, null: false
      t.string :name, null: false
      t.jsonb :raw_payload, null: false, default: {}

      t.timestamps
    end

    add_index :repositories, :github_id, unique: true

    create_table :push_events do |t|
      t.string :github_event_id, null: false
      t.jsonb :raw_payload, null: false, default: {}
      t.references :actor, null: false, foreign_key: true
      t.references :repository, null: false, foreign_key: true
      t.bigint :push_id, null: false
      t.string :ref, null: false
      t.string :head, null: false
      t.string :before_sha, null: false

      t.timestamps
    end

    add_index :push_events, :github_event_id, unique: true
  end
end
