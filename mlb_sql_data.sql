USE maven_advanced_sql;

-- Number schools that produced MLB players in each decade
SELECT 
    (FLOOR(yearID/10)*10) AS decade,
    COUNT(DISTINCT s.schoolID) AS num_schools
FROM schools s
LEFT JOIN school_details sd ON s.schoolID = sd.schoolID
GROUP BY decade
ORDER BY decade;

-- Top 5 schools that produced the highest number of MLB players
SELECT
	name_full,
    COUNT(DISTINCT playerID) AS num_players
FROM schools s
LEFT JOIN school_details sd ON s.schoolID = sd.schoolID
GROUP BY name_full
ORDER BY num_players DESC
LIMIT 5;

-- Top 3 schools in each decade with the highest number of players
WITH dec_stat AS (SELECT 
					(FLOOR(yearID/10) *10) AS decade,
					name_full,
					COUNT(DISTINCT playerID) AS num_players
				FROM schools s
				INNER JOIN school_details sd ON s.schoolID = sd.schoolID
				GROUP BY name_full, decade),

dec_num AS (SELECT 
				decade,
				name_full,
				num_players,
				ROW_NUMBER() OVER(PARTITION BY decade ORDER BY num_players DESC) AS num
			FROM dec_stat),

grpd_agg AS (SELECT
				decade,
				COUNT(name_full) AS num_sch
			FROM dec_num
			GROUP BY decade)

SELECT 
	dn.decade,
    name_full,
    num_players
FROM dec_num dn
INNER JOIN grpd_agg ga ON dn.decade = ga.decade
WHERE num_sch > 2 AND num IN (1,2,3)
ORDER BY decade DESC, num_players DESC;


-- Top 20% of teams in terms of average annual spending
WITH yr_sp AS (SELECT
					teamID,yearID,
					SUM(salary) AS total_sal
				FROM salaries
				GROUP BY teamID, yearID),
	
    team_avg AS (SELECT teamID,ROUND(AVG(total_sal)/1000000, 1) AS avg_spend_mill
					FROM yr_sp
					GROUP BY teamID
					ORDER BY avg_spend_mill DESC),
    
	pctile AS (SELECT teamID, avg_spend_mill, NTILE(5) OVER(ORDER BY avg_spend_mill DESC) AS pct
			FROM team_avg)
SELECT
	teamID,
	avg_spend_mill
FROM pctile
WHERE pct = 1;

-- Cummulative sum of spending over the years per team
WITH yr_sp AS (SELECT
					teamID,yearID,
					SUM(salary) AS total_sal
				FROM salaries
				GROUP BY teamID, yearID)
			
SELECT
	teamID, yearID,
    SUM(total_sal/1000000) OVER(PARTITION BY teamID ORDER BY yearID)
FROM yr_sp;

-- First year each team's cumulative spending surpassed 1 billion
WITH yr_sp AS (SELECT
					teamID,yearID,
					SUM(salary) AS total_sal
				FROM salaries
				GROUP BY teamID, yearID),
			
cum_sum AS (SELECT
				teamID, yearID,
				SUM(total_sal/1000000) OVER(PARTITION BY teamID ORDER BY yearID) c_sum
			FROM yr_sp),

cum_sum_srt AS (SELECT
	teamID, yearID,
    ROUND(c_sum/1000, 2) AS cumulative_sum_bill,
    ROW_NUMBER() OVER(PARTITION BY teamID ORDER BY c_sum) AS c_sum_order
FROM cum_sum
WHERE c_sum >= 1000)

SELECT teamID, yearID, cumulative_sum_bill
FROM cum_sum_srt
WHERE c_sum_order = 1;

/*
SELECT *
FROM players 
LIMIT 50000 */

-- Player career length
SELECT 
	nameGiven,
	TIMESTAMPDIFF(YEAR, birthdate, debut) AS starting_year,
    TIMESTAMPDIFF(YEAR, birthdate, finalGame) AS final_year,
    TIMESTAMPDIFF(YEAR, debut, finalGame) AS career_length
FROM 
		(SELECT nameGiven,
		CONVERT(CONCAT(birthYear, '-', birthMonth, '-', birthDay), DATE) AS birthDate,
		debut, finalGame
		FROM players) AS date_info
ORDER BY career_length DESC;

-- Starting and Ending teams
SELECT
	nameGiven, starting_year, starting_team, ending_year, ending_team
FROM 
	(SELECT p.playerID, nameGiven, YEAR(debut) AS starting_year,
		FIRST_VALUE(teamID) OVER(PARTITION BY p.playerID ORDER BY yearID) AS starting_team,
		YEAR(finalGame) AS ending_year, 
		FIRST_VALUE(teamID) OVER(PARTITION BY p.playerID ORDER BY yearID DESC) AS ending_team
	FROM players p
		INNER JOIN salaries s ON p.playerID = s.playerID) AS p_teams
GROUP BY nameGiven, starting_year, starting_team, ending_year, ending_team
ORDER BY starting_team, starting_year;

-- Players started and ended on the same team and also played for over a decade
SELECT
	nameGiven, starting_year, starting_team, ending_year, ending_team
FROM 
	(SELECT nameGiven, YEAR(debut) AS starting_year, yearID, p.playerID,
		FIRST_VALUE(teamID) OVER(PARTITION BY p.playerID ORDER BY yearID) AS starting_team,
		YEAR(finalGame) AS ending_year, 
		FIRST_VALUE(teamID) OVER(PARTITION BY p.playerID ORDER BY yearID DESC) AS ending_team
	FROM players p
		INNER JOIN salaries s ON p.playerID = s.playerID) AS p_teams
GROUP BY nameGiven, starting_year, starting_team, ending_year, ending_team
HAVING (starting_team = ending_team) AND (ending_year - starting_year > 10)
ORDER BY starting_team, starting_year;

-- Players with the same birthday
SELECT 
	CAST(CONCAT(birthYear, '-', birthMonth, '-', birthDay) AS DATE) AS birthdate,
    GROUP_CONCAT(nameGiven ORDER BY nameGiven SEPARATOR ', ') AS players
FROM players
GROUP BY birthdate
HAVING birthdate IS NOT NULL
ORDER BY birthdate;

-- % of players that bat right, left and both for each team
SELECT 
	s.teamID,
	ROUND(COUNT(CASE WHEN bats= 'R' THEN 1 ELSE NULL END)/COUNT(bats)*100, 1)  AS bats_right,
    ROUND(COUNT(CASE WHEN bats= 'L' THEN 1 ELSE NULL END)/COUNT(bats)*100, 1)  AS bats_left,
    ROUND(COUNT(CASE WHEN bats= 'B' THEN 1 ELSE NULL END)/COUNT(bats)*100, 1)  AS bats_both
FROM salaries s
LEFT JOIN players p ON s.playerID = p.playerID
GROUP BY s.teamID
ORDER BY s.teamID;

-- % Change in AVG heignt and Weight at debut game over the years and decade-over-decade difference
WITH db_avg AS (SELECT 
					(FLOOR(YEAR(debut)/10)*10) AS decade, AVG(height) avg_height, 
					AVG(weight) AS avg_weight
				FROM players
				GROUP BY (FLOOR(YEAR(debut)/10)*10)
				HAVING decade IS NOT NULL
				ORDER BY decade),
                
	avg_diff AS (SELECT decade,
					(avg_height - LAG(avg_height) OVER()) AS height_diff, 
					(avg_weight - LAG(avg_weight) OVER()) AS weight_diff
				FROM db_avg)

SELECT decade, height_diff, weight_diff
FROM avg_diff
WHERE height_diff IS NOT NULL OR weight_diff IS NOT NULL
	
