.PHONY: install dev build migrate rollback migrate-status test

install:
	shards install

dev:
	crystal run src/starter.cr

build:
	shards build --release

migrate:
	crystal run src/migrate.cr -- up

rollback:
	crystal run src/migrate.cr -- down

migrate-status:
	crystal run src/migrate.cr -- status

# make new-migration name=add_comments
new-migration:
	crystal run src/migrate.cr -- new $(name)

test:
	crystal spec
