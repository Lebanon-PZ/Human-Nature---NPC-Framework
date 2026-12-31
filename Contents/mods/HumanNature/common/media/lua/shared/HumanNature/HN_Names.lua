local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Look = require "HumanNature/HN_Look"

local Names = {}
HN.Names = Names

Names.ON = true
Names.OURS = 0.67
Names.DOUBLE = 0.09
Names.SAME = 3
Names.TRIES = 40
Names.rollHook = nil

local function words(s) local out = {} for w in string.gmatch(s, "%S+") do out[#out + 1] = (string.gsub(w, "_", " ")) end return out end

Names.MEN = words([[
James John Robert William Charles David Michael Larry Gary Ronald Donald Kenneth Jerry Roger Danny Billy Bobby Jimmy Johnny Terry
Steven Mark Timothy Jeffrey Kevin Brian Gregory Anthony Paul Stephen Douglas Dennis Randall Randy Ricky Rickey Phillip Keith Barry Tony
Carl Roy Ralph Raymond Harold Eugene Earl Clarence Walter Arthur Howard Fred Ernest Floyd Lloyd Clyde Virgil Homer Luther Elmer
Chester Hobert Hubert Herbert Leonard Norman Marvin Melvin Alvin Calvin Vernon Wendell Willard Woodrow Wilbur Orville Denver Dallas Delbert Delmer
Estill Everett Forrest Garnett Garland Gayle Glenn Glen Grover Hargis Harlan Hershel Hollis Ivan Jesse Kermit Lester Lonnie Lowell Lyle
Morris Oakley Oscar Otis Paris Preston Ransom Rayburn Roscoe Rufus Russell Shelby Silas Taylor Verlin Vester Wade Wesley Weldon Zachary
Christopher Jason Eric Scott Todd Chad Shawn Shane Travis Brad Bradley Brent Brett Craig Darrell Daryl Darren Derek Derrick Dewayne
Donnie Doug Duane Dwayne Dwight Eddie Edwin Ellis Elvis Emmett Franklin Freddie Gerald Gilbert Gordon Greg Harry Harvey Henry Herman
Hunter Isaac Jack Jackie Jacob Jamie Jared Jay Jeff Jeremy Jerome Jody Joel Joey Jonathan Jordan Joshua Justin Karl Kelly
Kent Kerry Kirk Kyle Lance Lee Leon Leroy Leslie Lewis Logan Louis Luke Mack Malcolm Marcus Marshall Martin Matthew Maurice
Micah Mickey Mitchell Monty Nathan Neal Neil Nelson Nicholas Noah Norris Oliver Orlando Owen Patrick Perry Pete Porter Quentin Ray
Reggie Rex Rob Rodney Roland Ronnie Ross Roy Rusty Ryan Sam Samuel Sanford Seth Sherman Sidney Stanley Stewart Stuart Sylvester
Ted Terrence Theodore Thomas Tim Tommy Toney Tracy Trent Troy Tyrone Van Vance Vernie Victor Vince Wallace Warren Wayne Will
Willie Willis Winfred Winston Woody Alonzo Amos Archie Asa Beecher Boyd Bruce Bryan Burl Burley Cecil Cletus Clifton Coleman Columbus
Cordell Curtis Dale Darnell Darrin Dewey Dexter Dillard Dorsey Doyle Edsel Elbert Elisha Ezra Farris Finley Foster French Gene Golden
Granville Green Hobart Hoyt Huey Ishmael Jarvis Junior Kendall Kirby Lafayette Lamar Landon Leland Lenville Linville Lucian Major Marion Mason
Merle Millard Mose Napoleon Norbert Odell Ollie Olin Ova Pearl Percy Pleas Prentice Ray Reuben Rhodes Royce Sterling Talmadge Thurman
Tilden Tolbert Truman Ulysses Verl Virl Wiley Winford Worley Bart Beau Blaine Brandon Bret Brock Caleb Casey Chip Clay
Clint Cody Cole Corey Dane Daniel Darius Dean Devon Dirk Dustin Dusty Gabe Garrett Gavin Grant Heath Ian Jake Jarrod
Jeb Jed Jess Kenny Kip Kurt Lane Lyndon Mitch Reid Rhett Rob Rocky Rory Shannon Skip Spencer Stacy Tate Tanner
Terrell Toby Trey Tyler Vaughn Wyatt Zeke Emerson Fielding Gillis Hiram Jasper Josiah Lige Lemuel Levi Moses Nimrod Obie Ples
]])
Names.WOMEN = words([[
Mary Patricia Linda Barbara Betty Brenda Carolyn Judy Shirley Wanda Joyce Phyllis Glenda Peggy Connie Rhonda Sharon Donna Debra Deborah
Pamela Teresa Theresa Cynthia Sandra Karen Kathy Tammy Lisa Kimberly Angela Melissa Tina Lori Robin Sherry Vicki Regina Anita Rita
Ruby Opal Hazel Pearl Goldie Gladys Mildred Thelma Edna Ethel Bertha Beulah Bessie Mabel Myrtle Irene Pauline Lucille Lorene Imogene
Geneva Wilma Velma Norma Juanita Anna Elizabeth Margaret Martha Helen Dorothy Virginia Frances Ruth Evelyn Marie Alice Louise Rose Lillian
Christine Janice Janet Jean Joan Joann Gail Faye Kay Sue Ann Nancy Carol Diane Diana Gloria Marilyn Beverly Jo Ella
Emma Eva Ida Clara Cora Dora Flora Nora Nola Lola Zella Della Stella Eula Beula Verna Verla Vesta Viola Violet
Amy Jennifer Michelle Heather Stephanie Christy Crystal Misty Tracy Stacy Stacey Dana Dawn April Amanda Jessica Sarah Rebecca Rachel Leslie
Leigh Laura Julie Jill Holly Heidi Gina Felicia Erin Emily Denise Christina Christa Cheryl Charlotte Cathy Carla Bridget Bonnie Beth
Becky Andrea Allison Alicia Wendy Vickie Vanessa Valerie Tonya Tonia Tanya Tamara Susan Suzanne Shelia Sheila Shelly Sherri Shannon Samantha
Sabrina Roberta Priscilla Penny Paula Pam Nina Natalie Monica Missy Mindy Melody Melinda Megan Marsha Marcia Lynn Lora Leah Latonya
Latasha Kristy Kristi Kristin Kristen Kerry Kelly Kelli Katrina Katie Katherine Jodi Joanna Jenny Jeanette Jan Jamie Jackie Ginger Georgia
Freda Freida Eunice Ernestine Erma Ellen Elaine Eileen Edith Drema Doris Dolores Delores Darlene Darla Dixie Daisy Crissy Coleen Colleen
Claudia Clarissa Cindy Charlene Celeste Cassandra Carrie Bobbie Billie Berniece Bernice Belinda Arlene Annette Angie Alma Agnes Ada Abigail Yvonne
Willa Whitney Trina Tasha Tabitha Sylvia Sonya Sondra Shawna Rosemary Rosalie Ramona Rhoda Reba Patsy Patty Ollie Olivia Oma Ora
Nell Nellie Nettie Mona Molly Minnie Mavis Maxine Maudie Mattie Marlene Maggie Madeline Mae Lula Luella Loretta Leona Lena Laverne
Lana Kendra Josephine Jewell Jewel Iva Iris Inez Ina Hattie Harriet Hannah Gwendolyn Gwen Georgetta Genevieve Fern Fay Fannie Esther
Essie Elsie Eliza Dottie Dovie Delphia Dessie Cordelia Clementine Chasity Chastity Carmen Candace Callie Britney Brandy Brandi Bethany Bernadette Aretha
Audrey Ashley Arminta Aileen Allie Amber Zelma Willadean Wilda Treva Tressie Texie Sudie Sophia Sadie Rosetta Rosa Retha Rena Quilla
Parthenia Orpha Nova Nadine Mossie Melba Marcella Lottie Lizzie Lillie Lexie Leota Laurel Kitty Jolene Hester Hallie Glenna Gertrude Flossie
]])
Names.MEN2 = words([[
Billy_Ray Billy_Joe Bobby_Joe Bobby_Ray Jimmy_Dale Jimmy_Ray Johnny_Lee James_Earl John_David John_Paul John_Henry Joe_Bob Jim_Bob Larry_Joe Jerry_Lee
Jesse_Lee Donnie_Ray Danny_Ray Tommy_Lee Ronnie_Dale Eddie_Ray J.D. J.T. J.C. J.B. R.C. R.L. T.J. L.B. D.J. C.W.
W.D. Mark_Allen William_Earl Charlie_Ray Bobby_Gene Billy_Gene Carl_Ray Roy_Lee Robert_Earl Joe_Don Jim_Tom Johnny_Ray Randy_Joe Ricky_Dale Willie_Ray
]])
Names.WOMEN2 = words([[
Mary_Beth Mary_Ann Mary_Lou Mary_Jo Mary_Alice Mary_Ellen Mary_Kate Betty_Jo Betty_Lou Bobbie_Jo Billie_Jo Peggy_Sue Barbara_Jean Norma_Jean Wanda_Sue
Linda_Sue Linda_Kay Brenda_Kay Donna_Jean Donna_Faye Debbie_Sue Patty_Ann Anna_Mae Ella_Mae Annie_Mae Ruby_Jean Ruth_Ann Sue_Ann Jo_Ann Carol_Ann
Terri_Lynn Tammy_Jo Tina_Marie Lisa_Marie Lou_Ann Laura_Beth Sara_Beth Sarah_Jane Emma_Jean Edna_Mae Bonnie_Sue Connie_Jo Martha_Ann Rose_Marie Willie_Mae
]])
Names.LAST = words([[
Smith Johnson Williams Jones Brown Davis Miller Wilson Moore Taylor Anderson Thomas Jackson White Harris Martin Thompson Robinson Clark Lewis
Lee Walker Hall Allen Young King Wright Hill Scott Green Adams Baker Nelson Carter Mitchell Roberts Turner Phillips Campbell Parker
Evans Edwards Collins Stewart Morris Rogers Reed Cook Morgan Bell Murphy Bailey Cooper Richardson Cox Howard Ward Peterson Gray James
Watson Brooks Kelly Sanders Price Bennett Wood Barnes Ross Henderson Coleman Jenkins Perry Powell Long Patterson Hughes Washington Butler Simmons
Foster Bryant Alexander Russell Griffin Hayes Myers Ford Hamilton Graham Sullivan Wallace Woods Cole West Jordan Owens Reynolds Fisher Ellis
Harrison Gibson McDonald Marshall Murray Freeman Wells Webb Simpson Stevens Tucker Porter Hunter Hicks Crawford Henry Boyd Mason Kennedy Warren
Combs Caudill Hatfield Napier Sizemore Begley Noe Vanover Couch Campbell Fugate Noble Ritchie Slone Hensley Saylor Asher Brock Helton Hoskins
Bowling Gabbard Gay Turner Deaton Herald Haddix Neace Stacy Spicer Strong Terry Watts Whitaker Banks Adkins Conley Cornett Craft Collier
Halcomb Holbrook Ison Kiser Mullins Newsome Osborne Potter Ratliff Sexton Stallard Sturgill Tackett Thacker Varney Blankenship Blackburn Coleman Hackney Hunt
Justice Lester Maynard McCoy Runyon Scalf Stiltner Stumbo Stratton Akers Boyd Hamilton Hall Howell Meade Moore Prater Reffitt Risner Salyer
Allen Arnett Back Barker Bach Dunn Elam Elkins Ferguson Frederick Gevedon Gullett Havens Helton Hurt Jett Lacy Lykins Mays McGuire
Montgomery Nickell Oldfield Patrick Peyton Rowland Rudd Shepherd Skaggs Stamper Tolson Trent Triplett Wages Wireman Abner Barger Baker Bishop Burns
Cope Estep Farmer Gibson Goins Gregory Harber Hoskins Hubbard Jarvis Lawson Ledford Ledington Lunsford Marcum Messer Mills Middleton Mosley Partin
Philpot Reid Roark Root Sasser Siler Smallwood Spurlock Stivers Swafford Taulbee Thacker Tincher Tuttle Wagers Warren Woods Yeary Alsip Anglin
Bray Bryant Cureton Croley Davenport Faulkner Foley Gilbert Hart Jasper Keith Lay Lovitt Meadors Patrick Perkins Prewitt Rains Rose Sharp
Stephens Strunk Sumner Taylor Teague Trammell Troxell Vanhook Vaughn Wilder Worley Abbott Acree Aldridge Alford Allgood Arvin Ashcraft Atherton Ballard
Barnett Basham Beard Beauchamp Berry Birdwhistell Blair Bland Blandford Board Boone Boswell Bowles Bratcher Breeden Brewer Broadus Buckler Buckman Burden
Burks Burnett Burris Cambron Cardwell Carrico Carrier Cartwright Cecil Chapman Chesser Childress Clements Clemons Coates Compton Corbett Coots Cravens Crume
Culver Cundiff Curtsinger Dawson Decker Dennison Devine Dowell Downs Drury Duvall Dye Edlin Embry Fackler Filiatreau French Fulkerson Gaddie Gardner
Geary Goodin Goodman Goodlett Gootee Greenwell Grimes Hagan Hager Hardesty Hardin Hargrove Hatcher Hawkins Hayden Head Higdon Hobbs Hodges Hornback
Houchens Howlett Humphrey Hutchins Ice Jewell Johns Keeling Keeney Kelley Kendall Kessinger Kidwell Knott Langley Lanham Lasley Lawrence Likens Lindsey
Livers Logsdon Lucas Luckett Lyons Mattingly Mahaney Masden Mather Maupin McCubbin McDowell McGuffin McKinley McMillen Meredith Metcalf Milam Miles Mingus
Minton Montague Mooney Mouser Mudd Nally Newton Norris Nunn Oller Ott Overall Owsley Padgett Parrett Payne Pearl Pence Peters Phelps
Pike Poole Popham Priddy Pruitt Puckett Quire Quiggins Ramsey Rayburn Redmon Riggs Riley Riney Robey Rogers Routt Rush Rutledge Sallee
Sanders Self Shain Sharp Shelton Shircliffe Shofner Shouse Skeeters Smallwood Spalding Sprowles Stiles Stinnett Stith Stone Summers Sutherland Tabb Tabor
Thomason Thornsberry Tharp Thurman Timberlake Todd Trowbridge Tungate Vance Vessels Vincent Vittitow Wade Wathen Weathers Wheatley Whelan Whitworth Willett Willis
Wimsatt Wise Wooldridge Wright Yates Yocum York Zinner Abell Ackerman Baumann Becker Bierman Bruner Dauenhauer Dietrich Ernst Fischer Fuchs Geiger
Goetz Graf Hoffman Huber Kaiser Keller Kessler Klein Koch Kraus Kremer Lutz Meyer Miller Mueller Nachtigall Oberhausen Pfeiffer Raque Reinhart
Ruppert Schaefer Schmidt Schneider Schroering Schulte Senn Steier Stengel Thieneman Vogt Wagner Weber Weis Werner Zimmerman Boyle Brady Burke Callahan
Carroll Casey Connolly Corcoran Coyle Daugherty Dolan Donahue Donovan Doyle Duffy Fitzgerald Flaherty Flynn Gallagher Hennessy Hogan Kearney Keane Lynch
Maloney McAuliffe McBride McCann McCarthy McDermott McGrath McKenna Monahan Moran Nolan Quinn Rafferty Reilly Shaughnessy Sheehan Tierney Tully Banks Booker
Bradford Braxton Bridgewater Broaddus Chatman Churchill Cosby Crittenden Cunningham Dickerson Douglas Dupree Elery Franklin Frazier Garrett Gaines Gamble Grundy Hampton
Hannah Harbin Hines Holloway Houston Hodge Huguely Ingram Jefferson Jemison Joiner Lyles Mack McAfee McClain McElroy McHenry Mayfield Merriweather Mumford
Neal Northington Offutt Outlaw Overstreet Pettus Pinkney Pitts Quarles Radcliffe Rhodes Rucker Sherley Shipp Shobe Sims Slaughter Spencer Stoner Stovall
Talbott Tandy Tate Tinsley Tisdale Townsend Trimble Tyler Unseld Wales Walton Weaver Whitney Wickliffe Wilkerson Wingate Winlock Woodson Yancey Younger
Garcia Hernandez Lopez Martinez Ramirez Rodriguez Nguyen Tran Pham Patel Khan Cho Ali Ortiz Rivera Santos Popov Haddad Shaheen Rossi
Bondurant Breckinridge Buckner Bullitt Clay Clore Cobb Combest Crider Croft Crowe Cruse Dabney Darnell Denham Dodson Doom Dorris Driskill Dulin
Durbin Eastridge Eaves Ezell Farris Feltner Finley Flener Fogle Forsythe Gaunce Givens Glass Goatley Grider Guffey Gupton Hacker Hale Harp
Harrod Haydon Hendrix Hibbs Hockensmith Holt Honaker Hume Isaacs Jaggers Jessee Judd Kash Kinser Kirtley Lamb Lile Lockard Lovelace Madden
Manning Massie McGlone McIntosh McPherson Mefford Moberly Moss Mounce Mynear Oakes Pennington Pigg Pitman Poynter Quisenberry Raisor Rankin Renfro Rigney
Rowe Royalty Scalf Shackleford Shearer Shelby Singleton Snapp Sparrow Stidham Stull Sudduth Swope Tapp Tipton Toler Traylor Tuggle Upchurch Utley
Vires Waddle Wash Westerfield Whitlock Wiggington Wilhoit Willoughby Withers Wolford Woosley Yewell Zachary Highbaugh Hazelip Doyel Duggins Lindsay Vincent Webster
]])

local floor = math.floor
local function roll()
    if Names.rollHook ~= nil then return Names.rollHook() end
    return ZombRand(10000) / 10000
end
local function oneOf(list) return list[math.min(#list, 1 + floor(roll() * #list))] end

local taken, firsts = nil, nil
local function key(first, last) return string.lower(tostring(first) .. " " .. tostring(last)) end
function Names.reset() taken, firsts = nil, nil end
function Names.note(rec)
    if taken == nil or rec.first == nil then return end
    local k = key(rec.first, rec.last)
    if taken[k] ~= nil then return end
    taken[k] = rec.id or true
    firsts[rec.first] = (firsts[rec.first] or 0) + 1
end
local function read()
    if taken ~= nil then return end
    taken, firsts = {}, {}
    for _, r in pairs(Store.records() or {}) do Names.note(r) end
    for i = 0, 3 do
        local p = getSpecificPlayer ~= nil and getSpecificPlayer(i) or nil
        local d = p ~= nil and HN.tryOnce("names.you", function() return p:getDescriptor() end) or nil
        if d ~= nil then taken[key(d:getForename(), d:getSurname())] = "you" end
    end
end

function Names.first(female)
    if roll() < Names.OURS then
        if roll() < Names.DOUBLE then return oneOf(female and Names.WOMEN2 or Names.MEN2) end
        return oneOf(female and Names.WOMEN or Names.MEN)
    end
    return HN.tryOnce("name.first", function() return SurvivorFactory.getRandomForename(female == true) end) or oneOf(female and Names.WOMEN or Names.MEN)
end
function Names.last()
    if roll() < Names.OURS then return oneOf(Names.LAST) end
    return HN.tryOnce("name.last", function() return SurvivorFactory.getRandomSurname() end) or oneOf(Names.LAST)
end

function Names.used(rec)
    read()
    local t = taken[key(rec.first, rec.last)]
    return t ~= nil and t ~= rec.id
end

function Names.freshFirst(rec)
    read()
    for i = 1, Names.TRIES do
        rec.first = Names.first(rec.female)
        if not Names.used(rec) and rec.first ~= rec.last and (i > 6 or (firsts[rec.first] or 0) < Names.SAME) then break end
    end
    if Names.used(rec) then
        local f = rec.first
        for i = 0, 25 do
            rec.first = f .. " " .. string.char(65 + i) .. "."
            if not Names.used(rec) then break end
        end
    end
    Names.note(rec)
end

local newName = Look.newName
Look.newName = function(rec)
    if not Names.ON then return newName(rec) end
    rec.last = Names.last()
    Names.freshFirst(rec)
end

function Names.married(rec)
    if not Names.ON then return end
    if Names.used(rec) then Names.freshFirst(rec) else Names.note(rec) end
end

Events.OnGameStart.Add(Names.reset)

return Names
