--  File     :  /lua/altaiutilities.lua

local import = import

local AIUtils = import('/lua/ai/aiutilities.lua')

local LOUDCONCAT    = table.cat
local LOUDCOPY      = table.copy
local LOUDENTITY    = EntityCategoryContains
local LOUDEQUAL     = table.equal
local LOUDFIND      = string.find
local LOUDFLOOR     = math.floor
local LOUDMAX       = math.max
local LOUDGETN      = table.getn
local LOUDINSERT    = table.insert
local LOUDMERGED    = table.merged
local LOUDPARSE     = ParseEntityCategory
local LOUDREMOVE    = table.remove
local LOUDSORT      = table.sort

local ForkTo    = ForkThread

local VDist2    = VDist2
local VDist2Sq  = VDist2Sq
local VDist3    = VDist3

local WaitTicks = coroutine.yield

--local AssignUnitsToPlatoon      = moho.aibrain_methods.AssignUnitsToPlatoon
--local IsBeingBuilt              = moho.unit_methods.IsBeingBuilt
--local IsIdleState               = moho.unit_methods.IsIdleState
--local IsUnitState               = moho.unit_methods.IsUnitState
local GetFractionComplete       = moho.entity_methods.GetFractionComplete
--local GetListOfUnits            = moho.aibrain_methods.GetListOfUnits
local GetNumUnitsAroundPoint    = moho.aibrain_methods.GetNumUnitsAroundPoint
local GetPosition               = moho.entity_methods.GetPosition
local GetPlatoonPosition        = moho.platoon_methods.GetPlatoonPosition
local GetPlatoonUnits           = moho.platoon_methods.GetPlatoonUnits
local GetUnitsAroundPoint       = moho.aibrain_methods.GetUnitsAroundPoint
local PlatoonExists             = moho.aibrain_methods.PlatoonExists

local TECH1         = categories.TECH1
local TECH2         = categories.TECH2
local TECH3         = categories.TECH3

local ALLUNITS      = categories.ALLUNITS
local ENGINEER      = categories.ENGINEER
local EXTRACTORS    = categories.MASSEXTRACTION
local MOBILE        = categories.MOBILE
local STRUCTURE     = categories.STRUCTURE
local SACU          = categories.SUBCOMMANDER
local WALL          = categories.WALL


local function NormalToBuildLocation(location)
	return {location[1], location[3], 0}
end
    
function AssistBody(self, eng, aiBrain)

    local assistData = self.PlatoonData.Assist
	
	local assisteeType = assistData.AssisteeType
	local locationType = eng.LocationType
    local BuilderManager = aiBrain.BuilderManagers[locationType]
	
    local assistee = false
	local assistRange = assistData.AssistRange or 80

    local beingBuilt = assistData.BeingBuiltCategories or ALLUNITS
    local assisteeCat = assistData.AssisteeCategory or ALLUNITS

	local ass_count = 0
	local beingbuiltcategory, assistList, platoonPos
    
    local GetPosition = GetPosition
    
    local VDist3 = VDist3
    local LOUDV3Sq = VDist3Sq
	
	-- this function will locate units needing assistance of the specific type --
	local function GetAssistees( beingbuiltcategory )

		if assisteeType == 'Factory' then
	
			return BuilderManager.FactoryManager:GetFactoriesWantingAssistance( beingbuiltcategory, assisteeCat )
		
		elseif assisteeType == 'Engineer' then
	
			return BuilderManager.EngineerManager:GetEngineersWantingAssistanceWithBuilding( beingbuiltcategory, assisteeCat )
		
		elseif assisteeType == 'Structure' then
	
			return BuilderManager.PlatoonFormManager:GetUnitsBeingBuilt( aiBrain, beingbuiltcategory, assisteeCat )
    
		elseif assisteeType == 'Any' then
		
			local list = {}
		
			list = LOUDCONCAT( list, BuilderManager.EngineerManager:GetEngineersWantingAssistanceWithBuilding( beingbuiltcategory, assisteeCat ))
            
            if table.empty(list) then
	
                list = LOUDCONCAT( list, BuilderManager.PlatoonFormManager:GetUnitsBeingBuilt( aiBrain, beingbuiltcategory, assisteeCat ))
            
            end

			return list
		end

		return {}
	end

	for k,catString in beingBuilt do

        beingbuiltcategory = catString

		assistList = GetAssistees( beingbuiltcategory )

        if assistList[1] then

			-- we'll use the base position rather than the engineer --
			platoonPos = BuilderManager.Position or false
 			
            LOUDSORT( assistList, function(a,b) local GetPosition = GetPosition local LOUDV3Sq = LOUDV3Sq return LOUDV3Sq( GetPosition(a), platoonPos) < LOUDV3Sq( GetPosition(b), platoonPos) end )

            for _,v in assistList do
			
				if not v.Dead then

					ass_count = ass_count + 1					
					
                    if VDist3( GetPosition(v), platoonPos) <= assistRange then
					
                        assistee = v
                        break
						
                    else
					
						LOG("*AI DEBUG "..aiBrain.Nickname.." Assistee at "..repr(v:GetPosition()).." beyond eng from "..eng.LocationType.." at "..repr(platoonPos).." assist range of "..assistRange)
						break
					end
                end
            end
        end

        if assistee then
            break
        end
    end

    if assistee and not eng.Dead then

        self:Stop()
		
        IssueGuard( {eng}, assistee )

		if LOUDENTITY( SACU, eng ) then
		
			IssueGuard( {eng}, assistee )
		end
    else
        eng.AssistPlatoon = nil
    end
	
end

function UnfinishedBody(self, eng, aiBrain)

    local assistData = self.PlatoonData.Assist

    local beingBuilt = assistData.BeingBuiltCategories or ALLUNITS
    local range = assistData.Range or 80
    
    local position = aiBrain.BuilderManagers[self.BuilderLocation].Position
	
    local category, assistList
    

    local function FindUnfinishedUnits(category)

        local GetFractionComplete = GetFractionComplete
	
        local unfinished = GetUnitsAroundPoint( aiBrain, category, position, range or 80, 'Ally' )
	
        for num, unit in unfinished do

            -- only our own unfinished units, as the UnfinishedUnits condition that starts this
            if not unit.Dead and unit.Army == aiBrain.ArmyIndex and GetFractionComplete(unit) < 1 and GetGuards(aiBrain, unit) < 1 then
                return unit
            end
            
        end
	
        return false
	
    end
    
    for _,category in beingBuilt do

        assistList = FindUnfinishedUnits(category)

		if assistList then
			break
        end
        
    end

    if assistList then
		
        self:Stop()

		eng.UnitBeingBuilt = assistList
        IssueGuard( {eng}, assistList )

	else
        eng.AssistPlatoon = nil
		--LOG("*AI DEBUG "..aiBrain.Nickname.." Unfinished finds no units")
    end
end

-- get a replacment - note - if a replacement is weighted at 100 then you never see the original units
-- this function willl not always return a result if the weight is less than 100 on the custom unit
-- at which point - the stock unit will be selected - this works differently from the factory built units
-- as in that case - the stock unit is always part of the selection process - see FBM for details
function GetTemplateReplacement(building, faction, customunits)

	local rand = Random(1,100)
	local possibles = {}
	local counter = 0

	for k,v in customunits do
		if rand <= v[2] then
			counter = counter + 1
			possibles[counter] = v[1]

		end
	end

	if counter > 0 then
		rand = Random(1,counter)
		return { { building, possibles[rand], } }
	end

	return false
end

-- This function finds any kind of available large base position (either start or expansion)
-- it prioritizes the Attack Plan first
-- added the check for 'allied' structures based on the baseradius in the engineer task
function AIFindBaseAreaForExpansion( aiBrain, locationType, radius, expradius, tMin, tMax, tRings, tType, eng)

    local BuilderManager    = aiBrain.BuilderManagers[locationType]
    local Position          = BuilderManager.Position or false
	
    -- this option (unused at the moment) allows us to base the checks on the engineers position
    -- you might use that on an engineer out in the field for example
	if eng then
		Position = eng
	end
	
    local minimum_baserange = 160 + (ScenarioInfo.IMAPSize/4)
  
	if Position then
	
		local Brains = ArmyBrains    

        local VDist3 = VDist3

        local basename, name, plantype, position
		local positions = {}

        --- try Attack Plan Stagepoints first
        if aiBrain.AttackPlan.StagePoints then

            for k, v in aiBrain.AttackPlan.StagePoints do

                if k > 0 and k < aiBrain.AttackPlan.StageCount + 1 then
            
                    plantype = aiBrain.AttackPlan.StagePoints[k].Type

                    -- the StagePoint must be on Land
                    if plantype == 'Land' or plantype == 'Amphibious' then

                        basename = aiBrain.AttackPlan.StagePoints[k].Name
                        position = aiBrain.AttackPlan.StagePoints[k].Position
                    
                        -- ignore Fake, Naval, or Defensive Point positions
                        if LOUDFIND(basename, 'Fake') or LOUDFIND(basename, 'Naval') or LOUDFIND(basename, 'Defensive') then
                            continue
                        end
                
                        -- check that nobody else already owns it, including ourselves, and that it's active
                        for _,brain in Brains do
                            if brain.BuilderManagers[basename].EngineerManager.Active then
                                basename = false
                                break
                            end
                        end
                    
                        -- if not owned then insert it into the positions table
                        if basename then
                            LOUDINSERT( positions, { Name = basename, Position = LOUDCOPY(position) } )
                        end
                    end    
                end
            end
        end
        
        --- otherwise normal selection process
        if LOUDGETN(positions) < 1 then
            positions = LOUDCONCAT(positions, AIUtils.AIGetMarkersAroundLocation( aiBrain, 'Blank Marker', Position, radius, tMin, tMax, tRings, tType))
            positions = LOUDCONCAT(positions, AIUtils.AIGetMarkersAroundLocation( aiBrain, 'Large Expansion Area', Position, radius, tMin, tMax, tRings, tType))
        end
	
		LOUDSORT(positions, function(a,b) local VDist2Sq = VDist2Sq return VDist2Sq(a.Position[1],a.Position[3], Position[1],Position[3]) < VDist2Sq(b.Position[1],b.Position[3], Position[1],Position[3] ) end )
	
		-- I put a check in here to eliminate not only the current position but any position within a range of the current position
		-- The idea of this is to give the AI an emphasis on expanding to cover a greater portion of the map
		-- this also minimizes overlap of the army pools 

        local removed = false
    
		-- loop thru all the positions
		for m,marker in positions do
        
            name        = marker.Name
            position    = marker.Position
	
			removed = false
		
			-- check all the other brains to see if they own it already
			for index,brain in Brains do
            
                if brain.BrainType != 'AI' or brain.Nickname == 'civilian' then
                    continue
                end
                
                local Manager = brain.BuilderManagers

                --- if this AI is actively using this marker, remove it (this won't find the MAIN position)
                if Manager[name].EngineerManager.Active then
                    removed = true
                    break
                end
                
                --- since MAIN (rather than the marker name) is used for a start position, we scan the co-ordinates
                local base = Manager['MAIN']
                
                --LOG("*AI DEBUG "..aiBrain.Nickname.." testing AI "..brain.Nickname.." MAIN at "..repr(base.Position).." against "..name.." at posn "..repr(position))
                
                if base.Position[1] == position[1] and base.Position[3] == position[3] then
                    removed = true
                    break
                end

			end
		
			if not removed then

				-- check if position is within range of my other bases
				for basename,base in aiBrain.BuilderManagers do
				
					-- ignore position if too close to existing counted bases (non-Sea)
					if (base.CountedBase and base.BaseType != 'Sea') and VDist3( base.Position, position ) < minimum_baserange then

						removed = true
						break
					end
				end
			
                -- check the location for allied structures at HALF the expansion radius --
				if not removed then
            
                    if GetNumUnitsAroundPoint( aiBrain, STRUCTURE - EXTRACTORS - WALL, position, expradius/2, 'Ally') < 1 then

                        return position, name
                    end
                    
				end
                
			end
            
		end

	end

	return false, false
end

-- This functions serves the role of finding open Start/Expansion markers which currently have no base on them
function AIFindBaseAreaForDP( aiBrain, locationType, radius, tMin, tMax, tRings, tType, eng)

	local Position = aiBrain.BuilderManagers[locationType].Position or false
	
	if eng then
        Position = GetPlatoonPosition(eng) or false
	end
    
	local Brains = ArmyBrains
  	
	local minimum_baserange = 160 + (ScenarioInfo.IMAPSize/4)

	if Position then

        local VDist3 = VDist3

        local basename, name, plantype, position
		local positions = {}
        
        if aiBrain.AttackPlan.StagePoints then

            -- first, we'll try to fill positions with those in the attack plan
            for k, v in aiBrain.AttackPlan.StagePoints do

                if k > 0 and k < aiBrain.AttackPlan.StageCount + 1 then
            
                    plantype = aiBrain.AttackPlan.StagePoints[k].Type

                    -- the StagePoint must be on Land
                    if plantype == 'Land' or plantype == 'Amphibious' then

                        basename = aiBrain.AttackPlan.StagePoints[k].Name
                        position = aiBrain.AttackPlan.StagePoints[k].Position
                    
                        -- ignore Fake, Naval, or Defensive Point positions
                        if LOUDFIND(basename, 'Fake') or LOUDFIND(basename, 'Naval') or LOUDFIND(basename, 'Defensive') then
                            continue
                        end
                
                        -- check that nobody else already owns it, including ourselves, and that it's active
                        for _,brain in Brains do
                            if brain.BuilderManagers[basename].EngineerManager.Active then
                                basename = false
                                break
                            end
                        end
                    
                        -- if not owned then insert it into the positions table
                        if basename then
                            LOUDINSERT( positions, { Name = basename, Position = LOUDCOPY(position) } )
                        end
                    end    
                end
            end
        end
       
        if LOUDGETN(positions) < 1 then
            positions = LOUDCONCAT(positions, AIUtils.AIGetMarkersAroundLocation( aiBrain, 'Blank Marker', Position, radius, tMin, tMax, tRings, tType))
            positions = LOUDCONCAT(positions, AIUtils.AIGetMarkersAroundLocation( aiBrain, 'Expansion Area', Position, radius, tMin, tMax, tRings, tType))
            positions = LOUDCONCAT(positions, AIUtils.AIGetMarkersAroundLocation( aiBrain, 'Large Expansion Area', Position, radius, tMin, tMax, tRings, tType))
        end

		LOUDSORT(positions, function(a,b) local VDist2Sq = VDist2Sq return VDist2Sq(a.Position[1],a.Position[3], Position[1],Position[3]) < VDist2Sq(b.Position[1],b.Position[3], Position[1],Position[3] ) end )
      
        local removed = false

		for m,marker in positions do
	
            name        = marker.Name
            position    = marker.Position
			removed     = false

			for index,brain in Brains do
            
                if brain.BrainType != 'AI' or brain.Nickname == 'civilian' then
                    continue
                end
                
                local Manager = brain.BuilderManagers

                --- if this AI is actively using this marker, remove it (this won't find the MAIN position)
                if Manager[name].EngineerManager.Active then
                    removed = true
                    break
                end
                
                --- since MAIN (rather than the marker name) is used for a start position, we scan the co-ordinates
                local base = Manager['MAIN']
                
                --LOG("*AI DEBUG "..aiBrain.Nickname.." testing AI "..brain.Nickname.." MAIN at "..repr(base.Position).." against "..name.." at posn "..repr(position))
                
                if base.Position[1] == position[1] and base.Position[3] == position[3] then
                    removed = true
                    break
                end

			end
		
			if not removed then

				-- check if position is within range of my other bases
				for basename,base in aiBrain.BuilderManagers do
				
					-- ignore position if too close to existing counted bases (non-Sea)
					if (base.CountedBase and base.BaseType != 'Sea') and VDist3( base.Position, position ) < minimum_baserange then

						removed = true
						break
					end
				end
			
                -- check the location for allied structures at the expansion radius --
				if not removed then
            
                    if GetNumUnitsAroundPoint( aiBrain, STRUCTURE - EXTRACTORS - WALL, position, 72, 'Ally') < 1 then

                        return position, name
                    end
                    
				end
           
			end
		end

	end

	return false, false
end

-- finds DP and EXPANSION BASE(regular not LARGE) markers
-- non-counted bases that operate as forward positions or intel gathering locations
function AIFindDefensivePointForDP( aiBrain, locationType, radius, tMin, tMax, tRings, tType, eng)

    local Position = aiBrain.BuilderManagers[locationType].Position or false
	
	if eng then
		Position = eng
	end

    local Brains = ArmyBrains

	local minimum_baserange = 125 + (ScenarioInfo.IMAPSize/4)
	
    if Position and aiBrain.PrimaryLandAttackBase and aiBrain.AttackPlan.Goal then

        local removed = false
 
        local VDist3 = VDist3
	
		-- this is the range that the current primary base is from the goal - new bases must be closer than this
        -- we'll use the current PRIMARY LAND BASE as the centrepoint for radius
        local test_position = aiBrain.BuilderManagers[aiBrain.PrimaryLandAttackBase].Position or Position
		local test_range = VDist3( test_position, aiBrain.AttackPlan.Goal )	

        local basename, name, plantype, position,test_distance
		local positions = {}
        
        if aiBrain.AttackPlan.StagePoints then

            -- first, we'll try to fill positions with those in the attack plan
            for k, v in aiBrain.AttackPlan.StagePoints do

                if k > 0 and k < aiBrain.AttackPlan.StageCount + 1 then
            
                    plantype = aiBrain.AttackPlan.StagePoints[k].Type

                    -- the StagePoint must be on Land
                    if plantype == 'Land' or plantype == 'Amphibious' then

                        basename = aiBrain.AttackPlan.StagePoints[k].Name
                        position = aiBrain.AttackPlan.StagePoints[k].Position
                    
                        if LOUDFIND(basename, 'Fake') or LOUDFIND(basename, 'Naval') then
                            continue
                        end
                
                        -- check that nobody else already owns it
                        for index,brain in Brains do
                            if brain.BuilderManagers[basename].EngineerManager.Active then
                                basename = false
                                break
                            end
                        end
                    
                        -- if not owned then insert it into the positions table
                        if basename then
                            LOUDINSERT( positions, { Name = basename, Position = LOUDCOPY(position) } )
                        end
                    end    
                end
            end
        end

        if LOUDGETN(positions) < 1 then
            positions = LOUDCONCAT( positions, AIUtils.AIGetMarkersAroundLocation( aiBrain, 'Defensive Point', test_position, radius, tMin, tMax, tRings, tType))
            positions = LOUDCONCAT( positions, AIUtils.AIGetMarkersAroundLocation( aiBrain, 'Expansion Area', test_position, radius, tMin, tMax, tRings, tType))
        end

		LOUDSORT(positions, function(a,b) local VDist2Sq = VDist2Sq return VDist2Sq(a.Position[1],a.Position[3], test_position[1],test_position[3]) < VDist2Sq(b.Position[1],b.Position[3], test_position[1],test_position[3] ) end )

        --LOG("*AI DEBUG "..aiBrain.Nickname.." Primary Land base is "..repr(aiBrain.PrimaryLandAttackBase).." distance to goal is "..test_range)
        --LOG("*AI DEBUG "..aiBrain.Nickname.." checking positions "..repr(positions))
       
		-- so we now have a list of ALL the DP positions on the map	-- loop thru the list and eliminate any that are already in use 
		for m,marker in positions do
	
            name        = marker.Name
            position    = marker.Position
            
			removed     = false

            --- check all AI brains
			for index,brain in Brains do
            
                if brain.BrainType != 'AI' or brain.Nickname == 'civilian' then
                    continue
                end
                
                local Manager = brain.BuilderManagers

                --- if this AI is actively using this marker, remove it (this won't find the MAIN position)
                if Manager[name].EngineerManager.Active then
                    removed = true
                    break
                end
                
                --- since MAIN (rather than the marker name) is used for a start position, we scan the co-ordinates
                local base = Manager['MAIN']
                
                --LOG("*AI DEBUG "..aiBrain.Nickname.." testing AI "..brain.Nickname.." MAIN at "..repr(base.Position).." against "..name.." at posn "..repr(position))
                
                if base.Position[1] == position[1] and base.Position[3] == position[3] then
                    removed = true
                    break
                end

			end
		
            -- check for being too close to my own bases
            -- and further away from the goal than the current Primary
			if not removed then

				for basename, base in aiBrain.BuilderManagers do
                
                    test_distance = VDist3( base.Position, position )   --- distance from this existing base to new marker

					if test_distance < minimum_baserange then
                    
                        --LOG("*AI DEBUG "..aiBrain.Nickname.." removed "..repr(name).." for minimum range to existing base "..repr(basename).." at "..test_distance )

						removed = true
						break
                    end
                end
                
                if not removed then
                    
                    test_distance = VDist3( aiBrain.AttackPlan.Goal, position ) --- distance from new marker to goal

                    if test_distance > test_range then  --- if new marker further to goal than existing primary
                    
                        --LOG("AI DEBUG "..aiBrain.Nickname.." removed "..repr(name).." at range "..test_distance.." >> than primary "..aiBrain.PrimaryLandAttackBase.." range "..test_range )

						removed = true
						break
					end

				end
			
                -- check the location for allied structures at the expansion radius --
				if not removed then
            
                    if GetNumUnitsAroundPoint( aiBrain, STRUCTURE - EXTRACTORS - WALL - TECH1, position, 50, 'Ally') < 1 then

                        return position, name
                    else
                    
                        local units = GetUnitsAroundPoint( aiBrain, STRUCTURE - WALL, position, 50, 'Ally')
                        
                        --- it's ourselves 
                        if units[1].ArmyIndex == aiBrain.ArmyIndex then
                            return position, name
                        end
                    end
                    
                    --LOG("AI DEBUG "..aiBrain.Nickname.." ignored "..repr(marker.Name).." due to proximal allied structures " )

				end	
			end
		end
	end

	return false, false
end

-- finds Naval DPs
function AIFindNavalDefensivePointForDP( aiBrain, locationType, radius, tMin, tMax, tRings, tType, eng)

    local Position = aiBrain.BuilderManagers[locationType].Position or false
	
	if eng then
		Position = eng
	end

	local Brains = ArmyBrains

	local minimum_baserange = 125 + (ScenarioInfo.IMAPSize/4)
	
    if Position and aiBrain.AttackPlan.Goal then

        local removed = false
 
        local VDist3 = VDist3

        local basename, name, plantype, position, PrimaryBase
		local positions = {}        

        local test_distance, test_position, test_range
        
		-- this is the range that the current primary base is from the goal - new bases must be closer than this
        if aiBrain.PrimarySeaAttackBase then
            PrimaryBase = aiBrain.PrimarySeaAttackBase
        else
            PrimaryBase = aiBrain.PrimaryLandAttackBase
        end

        test_position = PrimaryBase and aiBrain.BuilderManagers[PrimaryBase] and aiBrain.BuilderManagers[PrimaryBase].Position

        -- without a primary sea or land base (or when that base is gone) there is nothing to measure against
        -- same result as AIFindDefensivePointForDP without a primary land base
        if not test_position then
            return false, false
        end

		test_range = VDist3( test_position, aiBrain.AttackPlan.Goal )
        
        if aiBrain.AttackPlan.StagePoints then

            -- first, we'll try to fill positions with those in the attack plan
            for k, v in aiBrain.AttackPlan.StagePoints do

                if k > 0 and k < aiBrain.AttackPlan.StageCount + 1 then

                    -- the StagePoint must be in the Water
                    if aiBrain.AttackPlan.StagePoints[k].Type == 'Amphibious' then

                        basename = aiBrain.AttackPlan.StagePoints[k].Name
                        position = aiBrain.AttackPlan.StagePoints[k].Position
                        
                        ---LOG("*AI DEBUG "..aiBrain.Nickname.." Naval DP checking Stagepoint "..k.." "..repr(v))
                    
                        if not ( LOUDFIND(basename, 'NavalDefensive') or LOUDFIND(basename, 'WaterPN') ) then
                            continue
                        end
                
                        -- check the nobody else already owns it
                        for index,brain in Brains do
                            if brain.BuilderManagers[basename].EngineerManager.Active then
                                basename = false
                                break
                            end
                        end
                    
                        -- if not owned then insert it into the positions table
                        if basename then
                            LOUDINSERT( positions, { Name = basename, Position = LOUDCOPY(position) } )
                        end
                    end    
                end
            end
        end
        
        -- if the Attack Plan doesn't give us a position to use
        -- find one in the original fashion
        if LOUDGETN(positions) < 1 then
            positions = LOUDCONCAT(positions,AIUtils.AIGetMarkersAroundLocation( aiBrain, 'NavalDefensivePoint', test_position, radius, tMin, tMax, tRings, tType))
        end

		LOUDSORT(positions, function(a,b) local VDist2Sq = VDist2Sq return VDist2Sq(a.Position[1],a.Position[3], test_position[1],test_position[3]) < VDist2Sq(b.Position[1],b.Position[3], test_position[1],test_position[3] ) end )

        ---LOG("*AI DEBUG "..aiBrain.Nickname.." NAVAL DP Positions ARE "..repr(positions))
        
		-- so we now have a list of ALL the Naval DP positions on the map
		-- loop thru the list and eliminate any that are already in use
        -- or that aren't closer to the Goal position
		for m,marker in positions do
	
            name        = marker.Name
            position    = marker.Position
			removed     = false

            -- check if base in use already
			for _,brain in Brains do
		
                if brain.BrainType != 'AI' or brain.Nickname == 'civilian' then
                    continue
                end
                
				if brain.BuilderManagers[name].EngineerManager.Active then
					removed = true
					break
				end
			end
		
			-- if valid then range check it to OUR other bases
            -- with naval bases hosting amphibious units, we must be careful of overlap with ALL types of bases
			if (not removed) then

                -- check for being too close to my own bases
				for basename, base in aiBrain.BuilderManagers do
                
                    test_distance = VDist3( base.Position, position )   --- distance from this base to new marker
		
					if test_distance < minimum_baserange then
                    
                        ---LOG("*AI DEBUG "..aiBrain.Nickname.." removed "..repr(name).." for minimum range to existing base "..repr(basename).." at "..VDist3( base.Position, position ) )

						removed = true
						break
                    end
                end
                
                -- check for being further to goal than my current Primary
                if not removed then
                    
                    if aiBrain.BuilderManagers[PrimaryBase].Position then
                    
                        test_distance = VDist3( aiBrain.AttackPlan.Goal, position ) --- distance from new marker to goal

                        if test_distance > test_range then  --- if new marker further than existing Primary
                    
                            ---LOG("AI DEBUG "..aiBrain.Nickname.." removed "..repr(name).." at range "..test_distance.." >> than primary "..PrimaryBase.." range "..test_range )

                            removed = true
                            break
                        end
                    end
				end
		
				if not removed then
					return position, name
				end	

			end
		end
	end

	return false, false
end

-- finds Naval Areas
function AIFindNavalAreaForExpansion( aiBrain, locationType, radius, tMin, tMax, tRings, tType, eng)
    local threat_distance, threatdistance

    local Position = aiBrain.BuilderManagers[locationType].Position or false
	
	if eng then
		Position = eng
	end
	
	local Brains = ArmyBrains

	local minimum_baserange = 160 + (ScenarioInfo.IMAPSize/4)

    if Position then 

        local VDist3 = VDist3

        local basename, position
		local positions = {}

        positions = LOUDCONCAT(positions,AIUtils.AIGetMarkersAroundLocation( aiBrain, 'Naval Area', Position, radius, tMin, tMax, tRings, tType))
        
		LOUDSORT(positions, function(a,b) local VDist2Sq = VDist2Sq return VDist2Sq(a.Position[1],a.Position[3], Position[1],Position[3]) < VDist2Sq(b.Position[1],b.Position[3], Position[1],Position[3] ) end )
        
        local distance_from_base = false
        local distance_from_threat = false
        local threatresult = 1
        local threatTable = false
        local removed = false
        
        local choices = {}

		-- so we now have a list of ALL the Naval Area positions on the map
		for m,marker in positions do
	
            position = marker.Position
			removed = false

			for _,brain in Brains do
            
                if brain.BrainType != 'AI' or brain.Nickname == 'civilian' then
                    continue
                end
		
				-- if in use by another brain --
				if brain.BuilderManagers[marker.Name].EngineerManager.Active then
				
					removed = true
					break
				end
            end
            
            if not removed then

                -- range check against our other Sea bases
				for basename, base in aiBrain.BuilderManagers do

                    distance_from_base = VDist3( base.Position, position )
                    threat_distance = 0

					-- too close to one of our other bases
					if distance_from_base < minimum_baserange then
                    
                        --LOG("*AI DEBUG "..aiBrain.Nickname.." finds position "..repr(position).." too close to "..basename.." at "..distance_from_base )

						removed = true
						break
					end
                end
            end

            -- if still valid now we'll check threat and threat distance
            if not removed then

                -- distance from origin of engineer -- valued - closer is best - lower
                distance_from_base = LOUDFLOOR(VDist3( Position, position )) / minimum_baserange

                threatTable = aiBrain:GetThreatsAroundPosition( position, ScenarioInfo.IMAPBlocks + 2, true, tType)
                
                LOUDSORT( threatTable, function(a,b) local VDist2Sq = VDist2Sq return VDist2Sq(a[1],a[2], position[1],position[3]) < VDist2Sq(b[1],b[2], position[1],position[3] ) end )
                
                threatresult = distance_from_base

                for _,v in threatTable do
 
                    -- ignore any cells below tMax --
                    if v[3] > tMax then

                        -- the further threat is away - the better - lower
                        threatdistance = minimum_baserange / LOUDFLOOR( VDist2( v[1],v[2], position[1], position[3] ))

                        -- multiplied by relation to max threat allowed -- 
                        threatdistance = LOUDMAX( 1, v[3]/tMax ) * threatdistance * distance_from_base
                    
                        if threatdistance > threatresult then
                            threatresult = threatdistance
                        end
                    
                    end

                end
			end

			if not removed then
               
                LOUDINSERT( choices, {  DistThreatFactor = threatresult, Name = marker.Name, Position = position } )

			end						

		end
        
        if choices[1] then
        
            LOUDSORT( choices, function(a,b) return a.DistThreatFactor < b.DistThreatFactor end )
            
            return choices[1].Position, choices[1].Name
        else
            LOG("*AI DEBUG "..aiBrain.Nickname.." finds no unused NAVALAREA within "..radius)
        end
	else
        LOG("*AI DEBUG "..aiBrain.Nickname.." find NAVALAREA has no source position")
    end

	return false, false
end

-- these functions check various types of markers that dont have any allied structures in radius of the given categories
-- it also threat checks the markers and will return the closest one that passes both tests
-- this one checks both Start and Large Expansion bases
function AIFindBasePointNeedsStructure( aiBrain, locationType, radius, category, markerRadius, unitMax, tMin, tMax, tRings, tType)

    local Position = aiBrain.BuilderManagers[locationType].Position or false
	
    if Position then

        local catcheck = LOUDPARSE(category)

        local position
		local positions = {}
	
		-- both Start and Large Expansion Areas --
		positions = LOUDCONCAT(positions, AIUtils.AIGetMarkersAroundLocation( aiBrain, 'Blank Marker', Position, radius, tMin, tMax, tRings, tType))
		positions = LOUDCONCAT(positions, AIUtils.AIGetMarkersAroundLocation( aiBrain, 'Large Expansion Area', Position, radius, tMin, tMax, tRings, tType))	

		LOUDSORT(positions, function(a,b) local VDist2Sq = VDist2Sq return VDist2Sq(a.Position[1],a.Position[3], Position[1], Position[3]) < VDist2Sq(b.Position[1],b.Position[3], Position[1], Position[3] ) end )
    
		-- loop and check unit counts - exit on first good --
		for _,v in positions do
        
            position = v.Position
		
			if GetNumUnitsAroundPoint( aiBrain, catcheck, position, markerRadius, 'Ally') <= unitMax then
			
				return position, v.Name

            else

                local units = GetUnitsAroundPoint( aiBrain, STRUCTURE - WALL, position, 50, 'Ally')
                local count = 0

                --- it's ourselves
                for _, u in units do
                
                    if not u.Dead and  u.ArmyIndex != aiBrain.ArmyIndex then
                        count = count + 1
                    end
                end
                
                if count < unitMax then
                    return position, v.Name
                end

			end
		end
	end
	
	return false, false
end

-- as above but examines DPs and 'small' Expansion Areas
function AIFindDefensivePointNeedsStructure( aiBrain, locationType, radius, category, markerRadius, unitMax, tMin, tMax, tRings, tType)
	
    local Position = aiBrain.BuilderManagers[locationType].Position or false

    if Position then

        local catcheck = LOUDPARSE(category)
        
        local position
		local positions = {}
	
		-- both DPs and 'small' Expansion Areas --
		positions = LOUDCONCAT( positions, AIUtils.AIGetMarkersAroundLocation( aiBrain, 'Defensive Point', Position, radius, tMin, tMax, tRings, tType))
		positions = LOUDCONCAT( positions, AIUtils.AIGetMarkersAroundLocation( aiBrain, 'Expansion Area', Position, radius, tMin, tMax, tRings, tType))
    
		LOUDSORT( positions, function(a,b) local VDist2Sq = VDist2Sq return VDist2Sq( a.Position[1],a.Position[3], Position[1],Position[3] ) < VDist2Sq(b.Position[1],b.Position[3], Position[1],Position[3]) end )

		for _,v in positions do
        
            position = v.Position
		
			if GetNumUnitsAroundPoint( aiBrain, catcheck, position, markerRadius, 'Ally' ) <= unitMax then

				return position, v.Name

            else

                local units = GetUnitsAroundPoint( aiBrain, STRUCTURE - WALL, position, 50, 'Ally')
                local count = 0

                --- it's ourselves
                for _, u in units do
                
                    if not u.Dead and  u.ArmyIndex != aiBrain.ArmyIndex then
                        count = count + 1
                    end
                end
                
                if count < unitMax then
                    return position, v.Name
                end
			end	
		end
	end
	
	return false, false
end

-- as above but examines only LARGE Expansion Areas
function AIFindExpansionPointNeedsStructure( aiBrain, locationType, radius, category, markerRadius, unitMax, tMin, tMax, tRings, tType)

    local Position = aiBrain.BuilderManagers[locationType].Position or false

    if Position then

        local catcheck = LOUDPARSE(category)
        
        local position
		local positions = {}
	
		positions = LOUDCONCAT(positions, AIUtils.AIGetMarkersAroundLocation( aiBrain, 'Large Expansion Area', Position, radius, tMin, tMax, tRings, tType))

		LOUDSORT( positions, function(a,b) local VDist2Sq = VDist2Sq return VDist2Sq(a.Position[1],a.Position[3], Position[1],Position[3]) < VDist2Sq(b.Position[1],b.Position[3], Position[1],Position[3] ) end )	
		
		for k,v in positions do
        
            position = v.Position
		
			if AIUtils.GetNumberOfOwnUnitsAroundPoint( aiBrain, catcheck, position, markerRadius ) <= unitMax then

				return position, v.Name
			end
		end
	end
	
	return false, false
end

-- as above but for Naval DPs - new DPs must be better than current Primary
-- and there must be a water path between the current primary and the new choice
function AIFindNavalDefensivePointNeedsStructure( aiBrain, locationType, radius, category, markerRadius, unitMax, tMin, tMax, tRings, tType)

    local GetClosestPathNode            = import('/lua/ai/aiattackutilities.lua').GetClosestPathNodeInRadiusByLayer
    local PlatoonGenerateSafePathToLOUD = import('/lua/platoon.lua').Platoon.PlatoonGenerateSafePathToLOUD
 
    local Position = aiBrain.BuilderManagers[locationType].Position or false
	
    --LOG("*AI DEBUG "..aiBrain.Nickname.." "..locationType.." with radius "..radius.." marker radius "..markerRadius.." Units "..unitMax.." tMin "..tMin.." tMax "..tMax.." Rings "..tRings.." type "..tType.." on tick "..GetGameTick())

    --- we must have a Primary base - an Attack Plan - and the Primary must have a position value
    if Position and ( aiBrain.PrimarySeaAttackBase or aiBrain.PrimaryLandAttackBase ) and aiBrain.AttackPlan.Goal and ( aiBrain.BuilderManagers[aiBrain.PrimarySeaAttackBase].Position or aiBrain.BuilderManagers[aiBrain.PrimaryLandAttackBase].Position) then
        
        local AttackPlan    = aiBrain.AttackPlan
        local AttackGoal    = LOUDCOPY(AttackPlan.Goal)
        
        -- this gives us a Goal of the closest water node to the Attack Plan goal
        local reason, Goal, distance = GetClosestPathNode( AttackGoal,'Water', 600 )
        
        if not Goal then
            LOG("*AI DEBUG "..aiBrain.Nickname.." fails to find Water node near Attack Plan Goal for Naval DP within 600 - closest is "..distance.." on tick "..GetGameTick()  )
            return false, false
        end
        
		local Brains = ArmyBrains
        local catcheck = LOUDPARSE(category)
	
		-- minimum range that a DP can be from an existing naval position
		local minimum_baserange = 170 + (ScenarioInfo.IMAPSize/4)
       
        local position
		local positions = {}
        local removed
		local test_range = false
        local test_position = false
		
        local VDist2 = VDist2
        local VDist3 = VDist3
        
        local path, pathlength
 		
		-- this is the path distance that the current base is from the goal - new bases must be closer than this
		if aiBrain.PrimarySeaAttackBase then
            test_position = aiBrain.BuilderManagers[aiBrain.PrimarySeaAttackBase].Position
			path, reason, test_range = PlatoonGenerateSafePathToLOUD( aiBrain, 'AttackPlannerNavDP', 'Water', test_position, Goal, 10000, 250 )
		else
            test_position = aiBrain.BuilderManagers[aiBrain.PrimaryLandAttackBase].Position or false
			path, reason, test_range = PlatoonGenerateSafePathToLOUD( aiBrain, 'AttackPlannerNavDP', 'Amphibious', test_position, Goal, 10000, 200 )
		end
        
        --LOG("*AI DEBUG "..aiBrain.Nickname.." path to Goal "..repr(Goal).." from "..repr(test_position).." reason "..reason.." range "..test_range)
 
        -- first, we'll try to fill positions with those in the attack plan
        for k, v in AttackPlan.StagePoints do

            if k > 0 and k < AttackPlan.StageCount + 1 then

                -- the StagePoint must be Amphibious (Water)
                if AttackPlan.StagePoints[k].Type == 'Amphibious' then

                    local basename = AttackPlan.StagePoints[k].Name
                    local position = AttackPlan.StagePoints[k].Position
                
                    -- check ownership
                    for index,brain in Brains do

                        if brain.BuilderManagers[basename].EngineerManager.Active then
                            basename = false
                            break
                        end

                    end
                    
                    for _, base in aiBrain.BuilderManagers do
		
                        if VDist3( base.Position, position ) < minimum_baserange then
                    
                            --LOG("*AI DEBUG "..aiBrain.Nickname.." removed "..repr(basename).." for minimum range to an existing base "..VDist3( base.Position, position ) )

                            basename = false
                            break
						end
                    end
                    
                    -- if not owned then insert it into the positions table
                    if basename then
                        LOUDINSERT( positions, { Name = basename, Position = LOUDCOPY(position) } )
                    end
                end    
            end
        end
        
        if LOUDGETN(positions) < 1 then
            positions = LOUDCONCAT(positions, AIUtils.AIGetMarkersAroundLocation( aiBrain, 'NavalDefensivePoint', test_position or Position, radius, tMin, tMax, tRings, tType))
            positions = LOUDCONCAT(positions, AIUtils.AIGetMarkersAroundLocation( aiBrain, 'Naval Area', test_position or Position, radius, tMin, tMax, tRings, tType))
        end
    
		LOUDSORT( positions, function(a,b) local VDist2Sq = VDist2Sq return VDist2Sq( a.Position[1],a.Position[3], test_position[1],test_position[3] ) < VDist2Sq(b.Position[1],b.Position[3], test_position[1],test_position[3]) end )
        
		-- loop thru positions and do the structure/unit count check
		-- intended to insure that there are no allied units of same category within radius of this position
		for m,marker in positions do

            position = marker.Position
            removed = false

			for _,brain in Brains do
		
				-- if in use by another brain --
				if (not removed) and brain.BuilderManagers[marker.Name].EngineerManager.Active then
                
                    --LOG("*AI DEBUG "..aiBrain.Nickname.." removed "..repr(marker.Name).." owned by "..brain.Nickname )

					removed = true
					break
				end
			end
            
            if not removed then

                -- must be able to path from current Primary to new position and it must be 10% closer than existing base
                -- also prevents the AI from trying to locate naval DPs on an unconnected body of water
                path, reason, pathlength = PlatoonGenerateSafePathToLOUD( aiBrain, 'AttackPlanner', 'Water', test_position, position, 99999, 250 )

                if not path or pathlength > (test_range *.9) then
                
                    --LOG("*AI DEBUG "..aiBrain.Nickname.." removed "..repr(marker.Name).." for pathlength "..pathlength.." vs "..test_range*.9)
                    
                    continue
                end		
            end

			-- check if there are existing structures at the point
            -- and if the position meets the range parameters for existing bases or being closer to the goal
			if (not removed) and GetNumUnitsAroundPoint( aiBrain, catcheck, position, markerRadius, 'Ally' ) <= unitMax then

				for basename, base in aiBrain.BuilderManagers do
                
                    if base.EngineerManager.Active then
                        removed = true
                        break
                    end
		
					if VDist3( base.Position, position ) < minimum_baserange then
                    
                        --LOG("*AI DEBUG "..aiBrain.Nickname.." removed "..repr(marker.Name).." for minimum range to an existing base "..repr(basename).." at "..VDist3( base.Position, position ) )

						removed = true
						break
                    end

                    if VDist3( AttackGoal, position ) > test_range then
                    
                        --LOG("*AI DEBUG "..aiBrain.Nickname.." removed "..repr(marker.Name).." for range greater than current primary range "..VDist3( AttackGoal, position ) )

						removed = true
						break
					end
				end
		
				if not removed then
					return position, marker.Name
				end	
			end
		end
	end

	return false, false
	
end

-- as above but checks ONLY Start positions
function AIFindStartPointNeedsStructure( aiBrain, locationType, radius, category, markerRadius, unitMax, tMin, tMax, tRings, tType)
	
    local Position = aiBrain.BuilderManagers[locationType].Position or false

    if Position then

        local catcheck = LOUDPARSE(category)
        
        local position
		local positions = {}
	
		positions = LOUDCONCAT(positions, AIUtils.AIGetMarkersAroundLocation( aiBrain, 'Blank Marker', Position, radius, tMin, tMax, tRings, tType))
    
		LOUDSORT( positions, function(a,b) local VDist2Sq = VDist2Sq return VDist2Sq( a.Position[1],a.Position[3], Position[1],Position[3] ) < VDist2Sq(b.Position[1],b.Position[3], Position[1],Position[3]) end )
	
		for k,v in positions do
        
            position = v.Position
		
			if position[1] == Position[1] and position[3] == Position[3] then
			
				LOUDREMOVE( positions, k )
				break
			end
		end
    
		for _,v in positions do
		
			if GetNumUnitsAroundPoint( aiBrain, catcheck, position, markerRadius, 'Ally' ) <= unitMax then

				return position, v.Name
			end
		end
	end
	
	return false, false
end

-- finds a relatively safe area (one with the greatest number of specified allied units) within range
-- the runshield option multiplies the value of shields over other types and makes enemy shields more dangerous
-- if no safe point can be found, the base centre is reported --
function AIFindDefensiveAreaSorian( aiBrain, unit, category, range, runShield )

    if not unit.Dead then
	
        -- Build a grid to find units near
        local gridSize = range / 5
		
        if gridSize > 25 then
            gridSize = 25
        end
		
        local grid = {}
        local highPoint = false
        local highNum = -999999
		
        local unitPos = GetPosition(unit)
		
        local distance
		
        local startPosX, startPosZ = aiBrain:GetArmyStartPos()
		
        for i=-5,5 do
		
            for j=-5,5 do
			
                local height = GetTerrainHeight( startPosX - ( gridSize * i ), startPosZ - ( gridSize * j ) )
				
                if GetSurfaceHeight( startPosX - ( gridSize * i ), startPosZ - ( gridSize * j ) ) > height then
				
                    height = GetSurfaceHeight( startPosX - ( gridSize * i ), startPosZ - ( gridSize * j ) )
					
                end
				
                local checkPos = { startPosX - ( gridSize * i ), height, startPosZ - ( gridSize * j ) }
				
                local units = GetUnitsAroundPoint( aiBrain, category, checkPos, gridSize, 'Ally' )
				
                local tempNum = 0
				
                for _,v in units do
				
                    if ( LOUDENTITY( TECH3, v ) and not runShield ) or ( LOUDENTITY( TECH3, v ) and runShield and v:ShieldIsOn() ) then
					
                        tempNum = tempNum + 7
						
                    elseif ( LOUDENTITY( TECH2, v ) and not runShield ) or ( LOUDENTITY( TECH2, v ) and runShield and v:ShieldIsOn() ) then
					
                        tempNum = tempNum + 4
						
                    else
					
                        tempNum = tempNum + 1
						
                    end
					
                end
				
                local units = GetUnitsAroundPoint( aiBrain, MOBILE, checkPos, gridSize, 'Enemy' )
				
                for _,v in units do
				
                    if LOUDENTITY( TECH3, v ) then
					
                        tempNum = tempNum - 10
						
                    elseif LOUDENTITY( TECH2, v ) then
					
                        tempNum = tempNum - 5
						
                    else
					
                        tempNum = tempNum - 2
						
                    end
					
                end
				
                if not highNum or tempNum > highNum then

					highNum = tempNum
					distance = VDist2( unitPos[1], unitPos[3], checkPos[1], checkPos[3] )
					highPoint = checkPos
					
                elseif tempNum == highNum then
				
                    local tempDist = VDist2( unitPos[1], unitPos[3], checkPos[1], checkPos[3] )
					
                    if tempDist < distance then
					
                        highNum = tempNum
                        highPoint = checkPos
						
                    end
                end
            end
        end
		
		--LOG("*AI DEBUG Found defensive point at "..repr(highPoint))
		
		if not highPoint then
			local x,z = aiBrain:GetArmyStartPos()
			return { x, 0, z }
		else
			return highPoint
		end
		
    else
        return { 0, 0, 0 }
    end
end

function GetGuards( aiBrain, Unit)

	local engs = GetUnitsAroundPoint( aiBrain, ENGINEER, GetPosition(Unit), 20, 'Ally' )
	local count = 0
	local UpgradesFrom = __blueprints[Unit.BlueprintID].General.UpgradesFrom

	for k,v in engs do
	
		if v.UnitBeingBuilt == Unit and v != Unit then
			count = count + 1
		end
		
	end
	
	if UpgradesFrom and UpgradesFrom != 'none' then -- Used to filter out upgrading units
	
		-- only when that unit is really upgrading into this one (GetUnitsAroundPoint returns an empty table, not nil,
		-- when it finds nothing - and with radius 0 it does not find the unit being upgraded from)
		for _, oldUnit in GetUnitsAroundPoint( aiBrain, LOUDPARSE(UpgradesFrom), GetPosition(Unit), 1, 'Ally' ) do

			if oldUnit.UnitBeingBuilt == Unit then
				count = count + 1
				break
			end
		end
		
	end
	
	return count
end

-- this function will ping the map and/or put markers on the map
function AISendPing( position, pingType, army, message )

	local note = false
	
	if message then
		note = message
	end

	local PingTypes = {
       alert    = {Lifetime = 5, Mesh = 'alert_marker', Ring = '/game/marker/ring_yellow02-blur.dds', ArrowColor = 'yellow', Sound = 'UEF_Select_Radar'},
       attack   = {Lifetime = 5, Mesh = 'attack_marker', Ring = '/game/marker/ring_red02-blur.dds', ArrowColor = 'red', Sound = 'Aeon_Select_Radar'},
       marker   = {Lifetime = 2, Ring = '/game/marker/ring_yellow02-blur.dds', ArrowColor = 'yellow', Sound = 'UI_Main_IG_Click', Marker = true},
       move     = {Lifetime = 4, Mesh = 'move', Ring = '/game/marker/ring_blue02-blur.dds', ArrowColor = 'blue', Sound = 'Cybran_Select_Radar'},
	   warning  = {Lifetime = 4, Mesh = 'alert_marker', Ring = '/game/marker/ring_blue02-blur.dds', ArrowColor = 'blue', Sound = 'UI_Main_IG_Click'},
	}

	if PingTypes[pingType] then
	
		if not note then
		
			-- standard map pings --
			return import('/lua/simping.lua').SpawnPing( LOUDMERGED( {Owner = army - 1, Type = pingType, Location = position} , PingTypes[pingType] ) )
			
		else
			-- ping the map and place a marker --
			return import('/lua/simping.lua').SpawnPing( LOUDMERGED( {Owner = army - 1, Type = pingType, Location = position, Name = note, Color = 'ffe80a0a'} , PingTypes[pingType] ) )
			
		end
	end
	
end
