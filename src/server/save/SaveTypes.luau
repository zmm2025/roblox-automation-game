--!strict
-- What every place that keeps saves has in common.

-- An open save. Only one server has it at a time.
export type Session = {
	-- What is saved: an empty table for a new player. Replace it to play with it, even if nothing changes: one that isn't
	-- replaced counts as never used. Don't hold on to it after `ended`.
	data: any,
	-- Saves soon, and carries on.
	save: () -> (),
	-- Saves one last time and lets go of it. `saving` and `ended` are called before this returns.
	finish: () -> (),
}

-- Neither of these may yield.
export type Hooks = {
	-- It's about to be saved: the time to bring `data` up to date.
	saving: () -> (),
	-- It's no longer this server's, so changes to `data` are lost from now on. Called for `finish`, and when another
	-- server takes it over or this one shuts down.
	ended: () -> (),
}

export type Keeper = {
	-- For the log.
	name: string,
	-- Opens a player's save. Yields while it's open in another server, which is asked to finish with it. Keeps trying
	-- for as long as `isWanted`. Nil if it couldn't, and then nothing has been changed.
	open: (userId: number, hooks: Hooks, isWanted: () -> boolean) -> Session?,
}

return nil
