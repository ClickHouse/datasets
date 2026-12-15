-- Who fetches Rails: Bundler, the gem command, or something else. The user agent names the tool, and Bundler also says which of its commands ran.
SELECT toStartOfMonth(timestamp) AS month, user_agent.agent_name AS agent, count() AS downloads
FROM clickgems_downloads
WHERE gem = 'rails'
GROUP BY month, agent
ORDER BY month, downloads DESC;
