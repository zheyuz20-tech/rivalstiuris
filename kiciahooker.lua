--[[
    KICIAHOOKER | RIVALS / custom standalone interface
    Version: 2.0 | independent UI, no Rayfield or external downloads.
    Visual design: original implementation based on user-supplied reference image.

    Notes:
    - The local camera aimbot, ESP, target selector and UI are implemented here.
    - Auto-fire requires an executor with working input emulation.
    - Silent Aim is an optional experimental interception of ordinary client
      Mouse/Workspace rays. RIVALS-specific shot validation may ignore it.
    - "Undetectable" cannot be guaranteed. No anti-cheat bypass is provided.
    - Press RightShift on keyboard / KH floating button on touch to reopen.
    - Save as kiciahooker.lua (or main.lua for a GitHub raw loadstring).
]]

if not game:IsLoaded() then game.Loaded:Wait() end
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")
local LP = Players.LocalPlayer
if not LP then return end
local ENV = (type(getgenv)=="function" and getgenv()) or _G
if type(ENV.KiciaHooker)=="table" and type(ENV.KiciaHooker.Unload)=="function" then
    pcall(ENV.KiciaHooker.Unload)
end
if type(ENV.XB_RIVALS_CUSTOM)=="table" and type(ENV.XB_RIVALS_CUSTOM.Unload)=="function" then
    pcall(ENV.XB_RIVALS_CUSTOM.Unload)
end

local CONFIG_PATH = "kiciahooker_settings.json"
local DEFAULTS = {
    Enabled=false, SilentEnabled=false, TriggerEnabled=false, RageEnabled=false,
    DisableOnReload=false, OnlyOnScope=false, SwitchDelay=0, ReactionTime=0,
    AimbotType="Linear", Smoothing=2, Speed=3, Strength=0.5,
    TargetFOV=150, TargetConditions="Visible", TargetType="Center",
    TargetPartsAir="Head", TargetPartsGround="Head", PartSelection="Closest",
    GunSpecificEnabled=false, GunSelection="All weapons",
    TeamCheck=true, TargetDistance=1500, Prediction=true, PredictionStrength=0.09,
    AimHold=true, ShowFOV=true, LockTarget=true,
    SilentHitChance=100, SilentMaxAngle=18,
    TriggerRadius=12, TriggerDelay=0.12, TriggerRequireVisible=true,
    RageFOV=420, RageFireDelay=0.09,
    PlayerESP=false, ESPNames=true, ESPDistance=true, ESPChams=false,
    ESPTracers=false, ESPTeamCheck=true,
    Fullbright=false, CameraFOVEnabled=false, CameraFOV=80,
    WalkSpeedEnabled=false, WalkSpeed=24, JumpPowerEnabled=false, JumpPower=65,
    Noclip=false, AntiAFK=false,
    AutoSave=false, AutoLoad=true, MenuToggle="RightShift",
}
local C={}
for k,v in pairs(DEFAULTS) do C[k]=v end
local function hasFn(name) return type(ENV[name])=="function" end
local canSave=type(writefile)=="function" and type(readfile)=="function"
local function loadConfig(force)
    if not canSave then return false,"Files unavailable" end
    local ok,data=pcall(function() return HttpService:JSONDecode(readfile(CONFIG_PATH)) end)
    if not ok or type(data)~="table" then return false,"No saved configuration" end
    if not force and data.AutoLoad==false then return false,"Autoload disabled" end
    for k,v in pairs(data) do
        if DEFAULTS[k]~=nil and type(DEFAULTS[k])==type(v) then C[k]=v end
    end
    return true,"Configuration loaded"
end
local function saveConfig()
    if not canSave then return false,"File write not supported" end
    local ok=pcall(function() writefile(CONFIG_PATH,HttpService:JSONEncode(C)) end)
    return ok,ok and "Configuration saved" or "File write failed"
end
if canSave then loadConfig() end

local S={live=true,connections={},gui=nil,refresh={},esp={},mouseDown=false,
    lastTarget=nil,targetSince=0,readyAt=0,targetPart=nil,aimTarget=nil,
    lastTrigger=0,lastRage=0,lastEsp=0,dragging=false,tab="Combat",
    subTab="Aimbot",minimized=false,renderName="KiciaHooker_Render",
    status="Loaded",activeHum=nil,origWalk=nil,origJump=nil,origFov=nil,
    lightBackup={Ambient=Lighting.Ambient,OutdoorAmbient=Lighting.OutdoorAmbient,
        Brightness=Lighting.Brightness,ClockTime=Lighting.ClockTime},
    oldCollisions={},aimHeld=false,autoFireSupported=false,
    hookStatus="Not installed",fovGui=nil,
}
local function connect(signal,callback)
    local co=signal:Connect(callback)
    table.insert(S.connections,co)
    return co
end
local function create(class,props,parent)
    local inst=Instance.new(class)
    for k,v in pairs(props or {}) do inst[k]=v end
    if parent then inst.Parent=parent end
    return inst
end
local function corner(target,r)
    return create("UICorner",{CornerRadius=UDim.new(0,r or 7)},target)
end
local function stroke(target,color,width,trans)
    return create("UIStroke",{Color=color,Thickness=width or 1,Transparency=trans or 0},target)
end
local function padding(target,l,r,t,b)
    return create("UIPadding",{PaddingLeft=UDim.new(0,l or 0),PaddingRight=UDim.new(0,r or 0),
        PaddingTop=UDim.new(0,t or 0),PaddingBottom=UDim.new(0,b or 0)},target)
end

local COLOR={
    outer=Color3.fromRGB(7,8,13),
    bg=Color3.fromRGB(12,13,20),
    nav=Color3.fromRGB(10,12,19),
    surface=Color3.fromRGB(20,21,30),
    raised=Color3.fromRGB(25,26,37),
    hovered=Color3.fromRGB(36,36,48),
    line=Color3.fromRGB(42,44,57),
    accent=Color3.fromRGB(252,77,111),
    accent2=Color3.fromRGB(255,116,137),
    text=Color3.fromRGB(241,241,246),
    muted=Color3.fromRGB(154,156,172),
    dim=Color3.fromRGB(102,107,124),
    green=Color3.fromRGB(94,211,158),
}
local function txt(parent,text,size,color,bold,props)
    local p={Text=tostring(text),TextColor3=color or COLOR.text,TextSize=size or 12,
        Font=bold and Enum.Font.GothamBold or Enum.Font.Gotham,
        TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Center,
        BackgroundTransparency=1,BorderSizePixel=0}
    for k,v in pairs(props or {}) do p[k]=v end
    return create("TextLabel",p,parent)
end
local function btn(parent,text,props)
    local p={Text=tostring(text),TextColor3=COLOR.text,TextSize=12,
        Font=Enum.Font.GothamMedium,AutoButtonColor=false,BackgroundColor3=COLOR.raised,
        BorderSizePixel=0}
    for k,v in pairs(props or {}) do p[k]=v end
    local b=create("TextButton",p,parent);corner(b,6);return b
end
local function borderBottom(parent,y)
    return create("Frame",{Size=UDim2.new(1,0,0,1),Position=UDim2.fromOffset(0,y),
        BackgroundColor3=COLOR.line,BorderSizePixel=0},parent)
end
local function parentGui(gui)
    local ok,where=false,nil
    if type(gethui)=="function" then
        ok,where=pcall(gethui)
        if ok and where then local pass=pcall(function() gui.Parent=where end); if pass then return end end
    end
    if type(protectgui)=="function" then pcall(protectgui,gui) end
    if pcall(function() gui.Parent=CoreGui end) then return end
    gui.Parent=LP:WaitForChild("PlayerGui")
end
local GUI=create("ScreenGui",{Name="KiciaHooker_Standalone",IgnoreGuiInset=true,
    ResetOnSpawn=false,DisplayOrder=9500,ZIndexBehavior=Enum.ZIndexBehavior.Sibling},nil)
parentGui(GUI)
S.gui=GUI

-- Reference-inspired layout: dark KH vertical rail + three combat sub-tabs
local WIDTH,HEIGHT=758,514
local main=create("Frame",{Name="Window",AnchorPoint=Vector2.new(.5,.5),
    Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(WIDTH,HEIGHT),
    BackgroundColor3=COLOR.bg,BorderSizePixel=0,ClipsDescendants=true,Active=true},GUI)
corner(main,11);stroke(main,COLOR.line,1,0.1)
local scale=create("UIScale",{Scale=1},main)
local function updateScale()
    local cam=Workspace.CurrentCamera
    local v=cam and cam.ViewportSize or Vector2.new(1280,720)
    scale.Scale=math.clamp(math.min((v.X-16)/WIDTH,(v.Y-16)/HEIGHT),0.32,1)
end
updateScale()
local launcher=btn(GUI,"KH",{Name="OpenKicia",Size=UDim2.fromOffset(52,47),
    Position=UDim2.new(0,16,.45,0),Visible=false,TextSize=18,
    Font=Enum.Font.GothamBold,BackgroundColor3=COLOR.surface,TextColor3=COLOR.accent,
    ZIndex=10})
stroke(launcher,COLOR.accent,1.3,.25)

local nav=create("Frame",{Size=UDim2.fromOffset(61,HEIGHT),Position=UDim2.fromOffset(0,0),
    BackgroundColor3=COLOR.nav,BorderSizePixel=0},main)
create("Frame",{Size=UDim2.new(0,1,1,0),Position=UDim2.new(1,-1,0,0),
    BackgroundColor3=COLOR.line,BorderSizePixel=0},nav)
txt(nav,"KH",26,COLOR.accent,true,{Position=UDim2.fromOffset(12,9),
    Size=UDim2.fromOffset(45,45)})
local content=create("Frame",{Size=UDim2.new(1,-61,1,0),Position=UDim2.fromOffset(61,0),
    BackgroundTransparency=1},main)
local header=create("Frame",{Position=UDim2.fromOffset(15,0),Size=UDim2.new(1,-26,0,69),
    BackgroundTransparency=1,Active=true},content)
local heading=txt(header,"Combat",15,COLOR.text,true,
    {Position=UDim2.fromOffset(0,9),Size=UDim2.new(1,-100,0,23)})
local desc=txt(header,"Aim assistance, target lock, flick, and ragebot.",10,COLOR.muted,false,
    {Position=UDim2.fromOffset(0,31),Size=UDim2.new(1,-90,0,18)})
local minButton=btn(header,"—",{Size=UDim2.fromOffset(25,23),
    Position=UDim2.new(1,-56,0,11),BackgroundTransparency=1,TextSize=17})
local exitButton=btn(header,"×",{Size=UDim2.fromOffset(25,23),
    Position=UDim2.new(1,-27,0,11),BackgroundTransparency=1,TextSize=19})
borderBottom(content,62)
local body=create("Frame",{Position=UDim2.fromOffset(14,73),Size=UDim2.new(1,-28,1,-101),
    BackgroundTransparency=1},content)
local footer=create("Frame",{Position=UDim2.new(0,14,1,-27),Size=UDim2.new(1,-28,0,23),
    BackgroundTransparency=1},content)
local footerStatus=txt(footer,"Ready",10,COLOR.muted,false,{Size=UDim2.new(1,-160,1,0)})
txt(footer,"kiciahooker  •  v2.0",10,COLOR.dim,false,{Size=UDim2.fromOffset(156,23),
    Position=UDim2.new(1,-156,0,0),TextXAlignment=Enum.TextXAlignment.Right})

local navItems={
    {id="Combat",symbol="◎",label="Combat",hint="Aim assistance, target lock, flick, and ragebot."},
    {id="Player",symbol="♙",label="Player",hint="Movement and player-related controls."},
    {id="Visuals",symbol="◉",label="Visuals",hint="ESP and on-screen information."},
    {id="World",symbol="⊕",label="World",hint="Lighting and camera options."},
    {id="Settings",symbol="⚙",label="Settings",hint="Configuration, support and cleanup."},
}
local pages={}; local navBtns={}
for i,item in ipairs(navItems) do
    local n=btn(nav,item.symbol,{Size=UDim2.fromOffset(40,40),
        Position=UDim2.fromOffset(10,73+(i-1)*47),TextSize=21,
        BackgroundColor3=(i==1) and COLOR.surface or COLOR.nav,
        TextColor3=(i==1) and COLOR.accent or COLOR.muted})
    n.Name=item.id
    navBtns[item.id]=n
    local page=create("Frame",{Name=item.id,Visible=false,Size=UDim2.fromScale(1,1),
        BackgroundTransparency=1},body)
    pages[item.id]=page
end
-- Distinct pages; Combat uses horizontal subtab row and two independent scroll columns.
local combat=pages.Combat
local tabStrip=create("Frame",{Size=UDim2.new(1,0,0,43),BackgroundTransparency=1},combat)
local tabNames={"Aimbot","Silent Aim","Triggerbot","Ragebot"}
local subButtons={};local subPages={}
for i,name in ipairs(tabNames) do
    local w=(i==1 and 99) or (i==2 and 115) or (i==3 and 110) or 100
    local x=(i==1 and 0) or (i==2 and 104) or (i==3 and 224) or 339
    local b=btn(tabStrip,((i==1 and "⊙  ") or (i==2 and "◇  ") or
        (i==3 and "◈  ") or "◎  ")..name,{Size=UDim2.fromOffset(w,35),
        Position=UDim2.fromOffset(x,0),TextSize=11,BackgroundColor3=COLOR.bg,
        TextColor3=COLOR.muted})
    subButtons[name]=b
    local sp=create("Frame",{Name=name,Position=UDim2.fromOffset(0,46),
        Size=UDim2.new(1,0,1,-46),BackgroundTransparency=1,Visible=false},combat)
    subPages[name]=sp
end
local function createColumns(page)
    local left=create("ScrollingFrame",{Position=UDim2.fromOffset(0,0),
        Size=UDim2.new(.50,-5,1,0),ScrollBarThickness=2,
        ScrollBarImageColor3=COLOR.accent,ScrollingDirection=Enum.ScrollingDirection.Y,
        AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.fromOffset(0,0),
        BackgroundTransparency=1,BorderSizePixel=0},page)
    local right=create("ScrollingFrame",{Position=UDim2.new(.51,0,0,0),
        Size=UDim2.new(.49,0,1,0),ScrollBarThickness=2,
        ScrollBarImageColor3=COLOR.accent,ScrollingDirection=Enum.ScrollingDirection.Y,
        AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.fromOffset(0,0),
        BackgroundTransparency=1,BorderSizePixel=0},page)
    for _,col in ipairs({left,right}) do
        create("UIListLayout",{FillDirection=Enum.FillDirection.Vertical,
            SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,3)},col)
        padding(col,0,5,0,10)
    end
    return left,right
end
local function createPageScroll(page)
    local sc=create("ScrollingFrame",{Size=UDim2.fromScale(1,1),BorderSizePixel=0,
        BackgroundTransparency=1,ScrollBarThickness=3,
        ScrollBarImageColor3=COLOR.accent,AutomaticCanvasSize=Enum.AutomaticSize.Y,
        CanvasSize=UDim2.fromOffset(0,0)},page)
    create("UIListLayout",{Padding=UDim.new(0,7),SortOrder=Enum.SortOrder.LayoutOrder},sc)
    padding(sc,0,8,0,8)
    return sc
end
local function section(parent,text)
    txt(parent,text,12,COLOR.text,true,{Size=UDim2.new(1,0,0,27),LayoutOrder=1})
    create("Frame",{Size=UDim2.new(1,-6,0,1),BackgroundColor3=COLOR.line,
        BorderSizePixel=0,LayoutOrder=2},parent)
end
local function divider(parent)
    create("Frame",{Size=UDim2.new(1,-6,0,7),BackgroundTransparency=1},parent)
end
local function setStatus(message,good)
    S.status=message
    footerStatus.Text=message
    footerStatus.TextColor3=(good==true and COLOR.green) or (good==false and COLOR.accent2) or COLOR.muted
end
local function refreshAll()
    for _,fn in ipairs(S.refresh) do pcall(fn) end
end
local autosaveQueued=false
local function changed()
    if C.AutoSave and not autosaveQueued then
        autosaveQueued=true
        task.delay(0.75,function()
            autosaveQueued=false
            if S.live and C.AutoSave then saveConfig() end
        end)
    end
end
local function registerRefresh(fn)
    table.insert(S.refresh,fn);fn()
end
local function layoutIndex(parent)
    local nextIndex=(parent:GetAttribute("NextLayout") or 0)+1
    parent:SetAttribute("NextLayout",nextIndex)
    return nextIndex
end
local function head(parent,title)
    txt(parent,title,12,COLOR.text,true,{Size=UDim2.new(1,-5,0,26),
        LayoutOrder=layoutIndex(parent)})
end
local function line(parent)
    create("Frame",{Size=UDim2.new(1,-4,0,1),BorderSizePixel=0,
        BackgroundColor3=COLOR.line,LayoutOrder=layoutIndex(parent)},parent)
end
local function subHead(parent,title)
    txt(parent,title,11,COLOR.text,true,{Size=UDim2.new(1,-5,0,27),
        LayoutOrder=layoutIndex(parent)})
end
local function note(parent,content,color,height)
    return txt(parent,content,10,color or COLOR.muted,false,{Size=UDim2.new(1,-5,0,height or 40),
        TextWrapped=true,TextYAlignment=Enum.TextYAlignment.Top,
        LayoutOrder=layoutIndex(parent)})
end
local function toggle(parent,name,key,afterChange)
    local row=btn(parent,"",{Text="",Size=UDim2.new(1,-6,0,34),
        BackgroundColor3=COLOR.bg,LayoutOrder=layoutIndex(parent)})
    txt(row,name,11,COLOR.text,false,{Position=UDim2.fromOffset(7,0),
        Size=UDim2.new(1,-69,1,0)})
    local rail=create("Frame",{Position=UDim2.new(1,-44,.5,-9),
        Size=UDim2.fromOffset(31,18),BorderSizePixel=0,
        BackgroundColor3=COLOR.hovered},row);corner(rail,11)
    local knob=create("Frame",{Size=UDim2.fromOffset(14,14),
        BackgroundColor3=COLOR.text,Position=UDim2.fromOffset(2,2),
        BorderSizePixel=0},rail);corner(knob,9)
    local function refresh()
        rail.BackgroundColor3=C[key] and COLOR.accent or COLOR.hovered
        knob.Position=C[key] and UDim2.fromOffset(15,2) or UDim2.fromOffset(2,2)
    end
    registerRefresh(refresh)
    connect(row.MouseButton1Click,function()
        C[key]=not C[key];refresh();changed()
        if afterChange then pcall(afterChange,C[key]) end
    end)
    return row
end
local function slider(parent,name,key,lo,hi,step,display)
    local row=create("Frame",{Size=UDim2.new(1,-6,0,46),BackgroundColor3=COLOR.bg,
        BorderSizePixel=0,LayoutOrder=layoutIndex(parent)},parent)
    txt(row,name,11,COLOR.text,false,{Position=UDim2.fromOffset(7,0),
        Size=UDim2.new(1,-88,0,23)})
    local valueLabel=txt(row,"",10,COLOR.muted,false,{Position=UDim2.new(1,-76,0,0),
        Size=UDim2.fromOffset(65,23),TextXAlignment=Enum.TextXAlignment.Right})
    local track=create("Frame",{Position=UDim2.fromOffset(12,33),
        Size=UDim2.new(1,-34,0,3),BackgroundColor3=COLOR.line,
        BorderSizePixel=0},row);corner(track,3)
    local fill=create("Frame",{Size=UDim2.fromScale(0,1),BackgroundColor3=COLOR.accent,
        BorderSizePixel=0},track);corner(fill,3)
    local knob=create("Frame",{AnchorPoint=Vector2.new(.5,.5),
        Size=UDim2.fromOffset(11,11),Position=UDim2.fromScale(0,.5),
        BackgroundColor3=COLOR.text,BorderSizePixel=0},track);corner(knob,8)
    stroke(knob,COLOR.line,.7,.3)
    local hit=btn(row,"",{Text="",BackgroundTransparency=1,
        Position=UDim2.fromOffset(5,24),Size=UDim2.new(1,-11,0,20)})
    local dragging=false
    local function refresh()
        local val=math.clamp(C[key],lo,hi)
        local t=(val-lo)/(hi-lo)
        fill.Size=UDim2.fromScale(t,1)
        knob.Position=UDim2.fromScale(t,.5)
        if display then valueLabel.Text=display(val)
        else valueLabel.Text=(step<1 and string.format("%.2f",val) or tostring(val)) end
    end
    local function update(x)
        local alpha=math.clamp((x-track.AbsolutePosition.X)/math.max(1,track.AbsoluteSize.X),0,1)
        local new=math.floor((lo+alpha*(hi-lo))/step+.5)*step
        C[key]=math.clamp(new,lo,hi)
        refresh();changed()
    end
    connect(hit.InputBegan,function(input)
        if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
            dragging=true;update(input.Position.X)
        end
    end)
    connect(UIS.InputChanged,function(input)
        if dragging and (input.UserInputType==Enum.UserInputType.MouseMovement or
            input.UserInputType==Enum.UserInputType.Touch) then update(input.Position.X) end
    end)
    connect(UIS.InputEnded,function(input)
        if input.UserInputType==Enum.UserInputType.MouseButton1 or
            input.UserInputType==Enum.UserInputType.Touch then dragging=false end
    end)
    registerRefresh(refresh)
    return row
end
local currentMenu=nil
local function clearMenu()
    if currentMenu then pcall(function() currentMenu:Destroy() end);currentMenu=nil end
end
local function dropdown(parent,name,key,options)
    local row=create("Frame",{Size=UDim2.new(1,-6,0,37),
        BackgroundColor3=COLOR.bg,BorderSizePixel=0,
        LayoutOrder=layoutIndex(parent)},parent)
    txt(row,name,10,COLOR.text,false,{Size=UDim2.new(.50,-6,1,0),
        Position=UDim2.fromOffset(7,0)})
    local choose=btn(row,"",{Size=UDim2.new(.49,-6,0,30),
        Position=UDim2.new(.51,0,0,3),BackgroundColor3=COLOR.surface,
        TextSize=10,TextXAlignment=Enum.TextXAlignment.Left})
    padding(choose,8,17,0,0)
    local arrow=txt(row,"⌄",14,COLOR.muted,false,{Size=UDim2.fromOffset(13,30),
        Position=UDim2.new(1,-20,0,3)})
    local function refresh() choose.Text=tostring(C[key]) end
    registerRefresh(refresh)
    connect(choose.MouseButton1Click,function()
        if currentMenu then clearMenu();return end
        local camera=Workspace.CurrentCamera
        local h=camera and camera.ViewportSize.Y or 720
        local width=math.max(120,choose.AbsoluteSize.X)
        local listHeight=math.min(#options,7)*26+8
        local y=choose.AbsolutePosition.Y+choose.AbsoluteSize.Y+3
        if y+listHeight>h-12 then y=choose.AbsolutePosition.Y-listHeight-3 end
        local overlay=create("Frame",{Size=UDim2.fromOffset(width,listHeight),
            Position=UDim2.fromOffset(choose.AbsolutePosition.X,y),BackgroundColor3=COLOR.raised,
            BorderSizePixel=0,ZIndex=50,Active=true},GUI)
        currentMenu=overlay;corner(overlay,6);stroke(overlay,COLOR.line,1,0)
        local sc=create("ScrollingFrame",{Position=UDim2.fromOffset(3,4),
            Size=UDim2.new(1,-6,1,-8),BackgroundTransparency=1,BorderSizePixel=0,
            ScrollBarThickness=2,ScrollBarImageColor3=COLOR.accent,
            AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.fromOffset(0,0),ZIndex=51},overlay)
        create("UIListLayout",{SortOrder=Enum.SortOrder.LayoutOrder,
            Padding=UDim.new(0,0)},sc)
        for i,opt in ipairs(options) do
            local b=btn(sc,tostring(opt),{Size=UDim2.new(1,-2,0,26),
                BackgroundColor3=COLOR.raised,TextSize=10,
                TextXAlignment=Enum.TextXAlignment.Left,ZIndex=52,LayoutOrder=i})
            padding(b,8,0,0,0)
            if opt==C[key] then b.TextColor3=COLOR.accent2 end
            connect(b.MouseButton1Click,function()
                C[key]=opt;clearMenu();refresh();changed()
            end)
        end
    end)
    return row
end
local function action(parent,label,func)
    local b=btn(parent,label,{Size=UDim2.new(1,-6,0,34),
        BackgroundColor3=COLOR.surface,TextSize=11,
        LayoutOrder=layoutIndex(parent)})
    connect(b.MouseButton1Click,func)
    return b
end
local function setSub(name)
    S.subTab=name
    clearMenu()
    for id,p in pairs(subPages) do p.Visible=(id==name) end
    for id,b in pairs(subButtons) do
        b.BackgroundColor3=(id==name) and COLOR.surface or COLOR.bg
        b.TextColor3=(id==name) and COLOR.text or COLOR.muted
    end
end
local function setTab(id)
    S.tab=id
    clearMenu()
    for key,p in pairs(pages) do p.Visible=(key==id) end
    for key,b in pairs(navBtns) do
        b.BackgroundColor3=(key==id) and COLOR.surface or COLOR.nav
        b.TextColor3=(key==id) and COLOR.accent or COLOR.muted
    end
    for _,item in ipairs(navItems) do
        if item.id==id then
            heading.Text=item.label;desc.Text=item.hint
            break
        end
    end
end
for _,item in ipairs(navItems) do
    connect(navBtns[item.id].MouseButton1Click,function() setTab(item.id) end)
end
for _,name in ipairs(tabNames) do
    connect(subButtons[name].MouseButton1Click,function() setSub(name) end)
end

-- Screenshot-matching Aimbot page: two columns, short dark rows, pink accent.
local aimLeft,aimRight=createColumns(subPages.Aimbot)
head(aimLeft,"General");line(aimLeft)
toggle(aimLeft,"Enabled","Enabled")
toggle(aimLeft,"Disable On Reload","DisableOnReload")
toggle(aimLeft,"Enable Only On Scope","OnlyOnScope")
slider(aimLeft,"Switch Delay (s)","SwitchDelay",0,1.5,.05,function(x) return string.format("%.2f",x) end)
slider(aimLeft,"Reaction Time (s)","ReactionTime",0,1,.05,function(x) return string.format("%.2f",x) end)
dropdown(aimLeft,"Aimbot Type","AimbotType",{"Linear","Spring","Snap"})
slider(aimLeft,"Smoothing","Smoothing",0,10,.5,function(x) return string.format("%.1f",x) end)
slider(aimLeft,"Speed","Speed",1,15,.5,function(x) return string.format("%.1f",x) end)
slider(aimLeft,"Strength","Strength",.1,1,.05,function(x) return string.format("%.2f",x) end)
head(aimLeft,"Activation");line(aimLeft)
toggle(aimLeft,"Hold Aim Button (PC)","AimHold")
toggle(aimLeft,"Lock Current Target","LockTarget")
toggle(aimLeft,"Prediction","Prediction")
slider(aimLeft,"Prediction Time","PredictionStrength",0,.35,.01,function(x) return string.format("%.2f",x) end)

head(aimRight,"Target FOV");line(aimRight)
slider(aimRight,"FOV Radius (px)","TargetFOV",30,400,5,function(x) return tostring(x) end)
toggle(aimRight,"Show FOV Circle","ShowFOV")
dropdown(aimRight,"Target Conditions","TargetConditions",{"Visible","Visible + injured","Any"})
dropdown(aimRight,"Target Type","TargetType",{"Center","Nearest","Lowest health"})
dropdown(aimRight,"Target Parts In Air","TargetPartsAir",{"Head","Torso","Closest"})
dropdown(aimRight,"Target Parts On Ground","TargetPartsGround",{"Head","Torso","Closest"})
dropdown(aimRight,"Part Selection","PartSelection",{"Closest","Priority Head","Random"})
slider(aimRight,"Maximum Distance","TargetDistance",100,2500,100,function(x) return tostring(x) end)
toggle(aimRight,"Team Check","TeamCheck")
head(aimRight,"Gun Specific Settings");line(aimRight)
toggle(aimRight,"Enabled","GunSpecificEnabled")
dropdown(aimRight,"Gun","GunSelection",{"All weapons","Assault Rifle","Sniper","Shotgun","Handgun","Revolver","Uzi","Other"})

local silentLeft,silentRight=createColumns(subPages["Silent Aim"])
head(silentLeft,"Silent Aim");line(silentLeft)
toggle(silentLeft,"Enabled (experimental)","SilentEnabled",function(enabled)
    if enabled and S.installHooks then S.installHooks() end
end)
slider(silentLeft,"Hit Chance (%)","SilentHitChance",0,100,5,function(x) return tostring(x).."%" end)
slider(silentLeft,"Maximum Angle","SilentMaxAngle",3,90,1,function(x) return tostring(x).."°" end)
toggle(silentLeft,"Visible Targets Only","TriggerRequireVisible")
toggle(silentLeft,"Prediction","Prediction")
head(silentRight,"Compatibility");line(silentRight)
local silentStatus=note(silentRight,"Awaiting initialization",COLOR.muted,50)
note(silentRight,"Intercepts standard client Mouse.Hit/Target and raycasts. RIVALS may use other weapon internals, and the server decides damage.",COLOR.muted,93)
action(silentRight,"Install / Check Hook",function()
    if S.installHooks then S.installHooks() end
    silentStatus.Text="Silent hook: "..S.hookStatus
end)

local trigLeft,trigRight=createColumns(subPages.Triggerbot)
head(trigLeft,"Triggerbot");line(trigLeft)
toggle(trigLeft,"Enabled","TriggerEnabled")
toggle(trigLeft,"Visible Targets Only","TriggerRequireVisible")
toggle(trigLeft,"Team Check","TeamCheck")
slider(trigLeft,"Crosshair Radius","TriggerRadius",3,32,1,function(x) return tostring(x).."px" end)
slider(trigLeft,"Fire Delay (s)","TriggerDelay",.05,.5,.01,function(x) return string.format("%.2f",x) end)
head(trigRight,"Fire Input");line(trigRight)
local trigStatus=note(trigRight,"Checking executor input methods...",COLOR.muted,65)
note(trigRight,"Triggerbot aims at the crosshair target and uses local input emulation. It cannot force a server-confirmed hit.",COLOR.muted,95)
action(trigRight,"Check Input Support",function()
    if S.detectFire then S.detectFire() end
    trigStatus.Text=S.autoFireSupported and "Auto-fire: supported input method found" or
        "Auto-fire: no working input method found"
end)

local rageLeft,rageRight=createColumns(subPages.Ragebot)
head(rageLeft,"Ragebot");line(rageLeft)
toggle(rageLeft,"Enabled","RageEnabled")
toggle(rageLeft,"Team Check","TeamCheck")
toggle(rageLeft,"Prediction","Prediction")
slider(rageLeft,"Rage Target FOV","RageFOV",80,850,10,function(x) return tostring(x).."px" end)
slider(rageLeft,"Fire Delay","RageFireDelay",.05,.35,.01,function(x) return string.format("%.2f",x).."s" end)
head(rageRight,"Behaviour");line(rageRight)
note(rageRight,"Rapid local camera targeting and optional simulated firing. This does not bypass RIVALS server validation.",COLOR.muted,85)
action(rageRight,"Aim + Fire Status",function()
    if S.detectFire then S.detectFire() end
    setStatus(S.autoFireSupported and "Rage input method available" or "Rage aim only: input unavailable",S.autoFireSupported)
end)

local visPage=createPageScroll(pages.Visuals)
head(visPage,"Player ESP");line(visPage)
toggle(visPage,"Player ESP","PlayerESP")
toggle(visPage,"Names","ESPNames")
toggle(visPage,"Distance","ESPDistance")
toggle(visPage,"Chams / Highlights","ESPChams")
toggle(visPage,"Tracers","ESPTracers")
toggle(visPage,"Hide Teammates","ESPTeamCheck")
head(visPage,"Aim Overlay");line(visPage)
toggle(visPage,"Show FOV","ShowFOV")
slider(visPage,"Radius","TargetFOV",30,400,5,function(x) return tostring(x).."px" end)

local playerPage=createPageScroll(pages.Player)
head(playerPage,"Movement");line(playerPage)
toggle(playerPage,"Walk Speed Override","WalkSpeedEnabled")
slider(playerPage,"Walk Speed","WalkSpeed",16,60,1)
toggle(playerPage,"Jump Power Override","JumpPowerEnabled")
slider(playerPage,"Jump Power","JumpPower",50,125,5)
toggle(playerPage,"Noclip (local)","Noclip")
toggle(playerPage,"Anti AFK","AntiAFK")
note(playerPage,"Movement changes can be corrected by the game's server. Noclip is client-side only.",COLOR.muted,48)

local worldPage=createPageScroll(pages.World)
head(worldPage,"Lighting");line(worldPage)
toggle(worldPage,"Fullbright","Fullbright")
head(worldPage,"Camera");line(worldPage)
toggle(worldPage,"Override Camera FOV","CameraFOVEnabled")
slider(worldPage,"Camera FOV","CameraFOV",50,120,1,function(x) return tostring(x).."°" end)

local settingsPage=createPageScroll(pages.Settings)
head(settingsPage,"Configuration");line(settingsPage)
toggle(settingsPage,"Automatic Save","AutoSave")
toggle(settingsPage,"Automatic Load","AutoLoad")
local saveStatus=note(settingsPage,"Save settings to kiciahooker_settings.json if supported.",COLOR.muted,35)
action(settingsPage,"Save Configuration",function()
    local ok,msg=saveConfig();saveStatus.Text=msg;setStatus(msg,ok)
end)
action(settingsPage,"Load Configuration",function()
    local ok,msg=loadConfig(true)
    refreshAll();saveStatus.Text=msg;setStatus(msg,ok)
end)
action(settingsPage,"Reset Settings",function()
    for k,v in pairs(DEFAULTS) do C[k]=v end
    refreshAll();setStatus("Defaults restored",true);changed()
end)
head(settingsPage,"Application");line(settingsPage)
note(settingsPage,"RightShift opens or hides the menu. The KH floating icon works on touchscreen. No external UI libraries are used.",COLOR.muted,57)
local unloadButton=action(settingsPage,"UNLOAD KICIAHOOKER",function()
    if S.unload then S.unload() end
end)
unloadButton.TextColor3=COLOR.accent2

local function minimized(value)
    S.minimized=value;clearMenu()
    main.Visible=not value;launcher.Visible=value
end
connect(minButton.MouseButton1Click,function() minimized(true) end)
connect(launcher.MouseButton1Click,function() minimized(false) end)
connect(exitButton.MouseButton1Click,function() if S.unload then S.unload() end end)
-- Header dragging with touch + mouse; top command controls remain clickable.
local dragInput=nil;local dragStart=nil;local startPos=nil
connect(header.InputBegan,function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
        if input.Position.X >= exitButton.AbsolutePosition.X-10 then return end
        dragInput=input;dragStart=input.Position;startPos=main.Position
    end
end)
connect(UIS.InputChanged,function(input)
    if dragInput and dragStart and startPos and
        (input.UserInputType==Enum.UserInputType.MouseMovement or input.UserInputType==Enum.UserInputType.Touch) then
        local d=(input.Position-dragStart)/math.max(scale.Scale,.001)
        main.Position=UDim2.new(startPos.X.Scale,startPos.X.Offset+d.X,
            startPos.Y.Scale,startPos.Y.Offset+d.Y)
    end
end)
connect(UIS.InputEnded,function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
        dragInput=nil
    end
end)
setTab("Combat");setSub("Aimbot")

-- ============================================================
-- TARGETING: players, health, air/ground, visible rays, prediction
-- ============================================================
local function camNow() return Workspace.CurrentCamera end
local function isOpponent(player,teamCheck)
    if player==LP or not player.Parent then return false end
    if teamCheck and LP.Team and player.Team and LP.Team==player.Team then return false end
    local character=player.Character
    local hum=character and character:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health<=0 then return false end
    return true,character,hum
end
local function currentWeaponName()
    local char=LP.Character
    if not char then return nil end
    for _,it in ipairs(char:GetChildren()) do
        if it:IsA("Tool") then return it.Name end
    end
    -- Some FPS frameworks hide their equipped item in attributes instead of Tools.
    for _,host in ipairs({char,LP}) do
        for _,attr in ipairs({"EquippedWeapon","CurrentWeapon","Weapon","SelectedWeapon"}) do
            local name=host:GetAttribute(attr)
            if type(name)=="string" and #name>0 then return name end
        end
    end
    return nil
end
local function weaponMatches()
    if not C.GunSpecificEnabled or C.GunSelection=="All weapons" then return true end
    local name=currentWeaponName()
    if not name then return false end
    name=string.lower(name)
    local selected=string.lower(C.GunSelection)
    if selected=="other" then
        for _,n in ipairs({"assault","sniper","shotgun","handgun","revolver","uzi"}) do
            if string.find(name,n,1,true) then return false end
        end
        return true
    end
    return string.find(name,selected,1,true)~=nil
end
local function reloading()
    local char=LP.Character
    if not char then return false end
    local tool=char:FindFirstChildOfClass("Tool")
    for _,obj in ipairs({char,LP,tool}) do
        if obj then
            for _,attribute in ipairs({"Reloading","IsReloading","IsReload","Reload"}) do
                local value=obj:GetAttribute(attribute)
                if type(value)=="boolean" and value then return true end
                local marker=obj:FindFirstChild(attribute)
                if marker and marker:IsA("BoolValue") and marker.Value then return true end
            end
        end
    end
    return false
end
local function isScoped()
    local camera=camNow()
    if UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then return true end
    -- Non-Tool/mobile FPS weapons can report scope by reducing camera FOV.
    if camera and camera.FieldOfView<=55 then return true end
    return false
end
local function getCenter(camera)
    local v=camera.ViewportSize
    return Vector2.new(v.X*.5,v.Y*.5)
end
local ownRay=false
local function clearRay(origin,destination,character)
    local diff=destination-origin
    if diff.Magnitude<=.1 then return true end
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={LP.Character or Workspace.CurrentCamera}
    params.IgnoreWater=true
    ownRay=true
    local success,result=pcall(function() return Workspace:Raycast(origin,diff,params) end)
    ownRay=false
    if not success then return false end
    return not result or (result.Instance and result.Instance:IsDescendantOf(character))
end
local function airborne(hum)
    return hum.FloorMaterial==Enum.Material.Air
end
local function partCandidates(character)
    local list={}
    for _,name in ipairs({"Head","UpperTorso","Torso","HumanoidRootPart","LowerTorso"}) do
        local part=character:FindFirstChild(name)
        if part and part:IsA("BasePart") then table.insert(list,part) end
    end
    return list
end
local function findPart(character,hum,camera)
    local candidates=partCandidates(character)
    if #candidates==0 then return nil end
    local mode=airborne(hum) and C.TargetPartsAir or C.TargetPartsGround
    local center=getCenter(camera)
    local function closestCandidate()
        local chosen,dist=nil,math.huge
        for _,part in ipairs(candidates) do
            local v,visible=camera:WorldToViewportPoint(part.Position)
            if visible and v.Z>0 then
                local distance=(Vector2.new(v.X,v.Y)-center).Magnitude
                if distance<dist then chosen,dist=part,distance end
            end
        end
        return chosen or candidates[1]
    end
    if C.PartSelection=="Priority Head" then
        return character:FindFirstChild("Head") or candidates[1]
    elseif C.PartSelection=="Random" then
        -- Stable within a second, avoids wildly switching every render frame.
        local index=((math.floor(os.clock())+#character.Name) % #candidates)+1
        return candidates[index]
    end
    if mode=="Head" then
        return character:FindFirstChild("Head") or candidates[1]
    elseif mode=="Torso" then
        return character:FindFirstChild("UpperTorso") or
            character:FindFirstChild("Torso") or character:FindFirstChild("HumanoidRootPart") or candidates[1]
    end
    return closestCandidate()
end
local function predictPosition(part,cam)
    if not part then return nil end
    local pos=part.Position
    if C.Prediction then
        -- Configurable temporal lead (not weapon-specific projectile physics).
        local distance=(cam.CFrame.Position-pos).Magnitude
        local timeLead=math.clamp(C.PredictionStrength*(distance/300)^.35,0,.35)
        pos=pos+part.AssemblyLinearVelocity*timeLead
    end
    return pos
end
local function candidate(player,camera,range,requireVisible,teamCheck)
    local ok,char,hum=isOpponent(player,teamCheck)
    if not ok then return nil end
    if C.TargetConditions=="Visible + injured" and hum.Health>=hum.MaxHealth then return nil end
    local part=findPart(char,hum,camera)
    if not part then return nil end
    local pos=predictPosition(part,camera)
    local dist=(pos-camera.CFrame.Position).Magnitude
    if dist>C.TargetDistance then return nil end
    local screen,onscreen=camera:WorldToViewportPoint(pos)
    if not onscreen or screen.Z<=0 then return nil end
    local p2=Vector2.new(screen.X,screen.Y)
    local radial=(p2-getCenter(camera)).Magnitude
    if radial>range then return nil end
    if requireVisible or C.TargetConditions~="Any" then
        if not clearRay(camera.CFrame.Position,part.Position,char) then return nil end
    end
    local score=radial
    if C.TargetType=="Nearest" then score=dist
    elseif C.TargetType=="Lowest health" then score=hum.Health/math.max(1,hum.MaxHealth) end
    return {player=player,char=char,hum=hum,part=part,point=pos,
        radial=radial,distance=dist,score=score}
end
local function bestTarget(camera,range,requireVisible,teamCheck)
    local best=nil
    for _,player in ipairs(Players:GetPlayers()) do
        local c=candidate(player,camera,range,requireVisible,teamCheck)
        if c and (not best or c.score<best.score) then best=c end
    end
    -- Hold onto a target if they're still in the permitted FOV.
    if C.LockTarget and S.lastTarget and best and best.player~=S.lastTarget then
        local old=candidate(S.lastTarget,camera,range,requireVisible,teamCheck)
        if old then return old end
    end
    return best
end
local function chooseTarget(cam,range,forceVisible)
    return bestTarget(cam,range,forceVisible,C.TeamCheck)
end

-- ============================================================
-- INPUT EMULATION: optional, never advertise a fire capability as verified
-- ============================================================
local mouseClick=(type(mouse1click)=="function" and mouse1click) or
    (type(ENV.mouse1click)=="function" and ENV.mouse1click) or nil
local mousePress=(type(mouse1press)=="function" and mouse1press) or
    (type(ENV.mouse1press)=="function" and ENV.mouse1press) or nil
local mouseRelease=(type(mouse1release)=="function" and mouse1release) or
    (type(ENV.mouse1release)=="function" and ENV.mouse1release) or nil
local VIM=nil
pcall(function() VIM=game:GetService("VirtualInputManager") end)
local function detectFire()
    S.autoFireSupported=(mouseClick~=nil) or (mousePress~=nil and mouseRelease~=nil) or (VIM~=nil)
    trigStatus.Text=S.autoFireSupported and
        "Input interface found (not verified inside RIVALS)." or
        "No mouse emulation interface available."
    return S.autoFireSupported
end
S.detectFire=detectFire
local function emitFire()
    local ok=false
    if mouseClick then ok=pcall(mouseClick)
    elseif mousePress and mouseRelease then
        ok=pcall(mousePress)
        if ok then
            task.delay(.025,function() pcall(mouseRelease) end)
        end
    elseif VIM then
        local cam=camNow()
        local v=cam and cam.ViewportSize or Vector2.new(800,600)
        ok=pcall(function()
            VIM:SendMouseButtonEvent(v.X/2,v.Y/2,0,true,game,0)
            VIM:SendMouseButtonEvent(v.X/2,v.Y/2,0,false,game,0)
        end)
    end
    if not ok then
        S.autoFireSupported=false
        setStatus("Auto-fire call failed in this executor",false)
    end
    return ok
end

-- ============================================================
-- EXPERIMENTAL SILENT AIM: normal Mouse / Workspace client ray hooks.
-- Hooks are installed only if the user enables Silent Aim or requests a check.
-- They do not bypass game-specific remote / server combat validation.
-- ============================================================
local shared=ENV.KiciaHookerHooks
if type(shared)~="table" then
    shared={installed=false,indexInstalled=false,namecallInstalled=false,runtime=nil}
    ENV.KiciaHookerHooks=shared
end
local runtime={live=true,target=nil,settings=C}
shared.runtime=runtime
local function chosenSilentPart()
    local rt=shared.runtime
    if not rt or not rt.live or not rt.settings.SilentEnabled then return nil end
    local tar=rt.target
    if not tar or not tar.part or not tar.part.Parent then return nil end
    if math.random(1,100)>rt.settings.SilentHitChance then return nil end
    return tar
end
local function eligibleSilent(origin,direction,t)
    local cam=camNow()
    if not cam or typeof(origin)~="Vector3" or typeof(direction)~="Vector3" then return nil end
    if direction.Magnitude<20 or (origin-cam.CFrame.Position).Magnitude>20 then return nil end
    local vec=t.point-origin
    if vec.Magnitude<.1 then return nil end
    local dot=math.clamp(vec.Unit:Dot(direction.Unit),-1,1)
    local angle=math.deg(math.acos(dot))
    if angle>C.SilentMaxAngle then return nil end
    return vec.Unit*direction.Magnitude
end
local function installHooks()
    if shared.installed then
        S.hookStatus="Installed (compatibility not verified)"
        silentStatus.Text=S.hookStatus
        return true
    end
    local hm=(type(hookmetamethod)=="function" and hookmetamethod) or ENV.hookmetamethod
    local nc=(type(newcclosure)=="function" and newcclosure) or ENV.newcclosure
    local getmethod=(type(getnamecallmethod)=="function" and getnamecallmethod) or ENV.getnamecallmethod
    local caller=(type(checkcaller)=="function" and checkcaller) or ENV.checkcaller
    if type(hm)~="function" or type(getmethod)~="function" or type(caller)~="function" then
        S.hookStatus="Unsupported: executor lacks hook/checkcaller API"
        silentStatus.Text=S.hookStatus
        setStatus(S.hookStatus,false)
        return false
    end
    local safeClosure=(type(nc)=="function" and nc) or function(f) return f end
    local oldNamecall
    local okNamecall=pcall(function()
        oldNamecall=hm(game,"__namecall",safeClosure(function(self,...)
            local method=getmethod()
            local rt=shared.runtime
            if rt and rt.live and rt.settings.SilentEnabled and not caller() and not ownRay and
                self==Workspace and (method=="Raycast" or method=="FindPartOnRay" or
                method=="FindPartOnRayWithIgnoreList") then
                local t=chosenSilentPart()
                if t then
                    local args={...}
                    if method=="Raycast" then
                        local redirected=eligibleSilent(args[1],args[2],t)
                        if redirected then
                            args[2]=redirected
                            return oldNamecall(self,table.unpack(args))
                        end
                    elseif typeof(args[1])=="Ray" then
                        local ray=args[1]
                        local redirected=eligibleSilent(ray.Origin,ray.Direction,t)
                        if redirected then
                            args[1]=Ray.new(ray.Origin,redirected)
                            return oldNamecall(self,table.unpack(args))
                        end
                    end
                end
            end
            return oldNamecall(self,...)
        end))
    end)
    shared.namecallInstalled=okNamecall
    local oldIndex
    local okIndex=pcall(function()
        oldIndex=hm(game,"__index",safeClosure(function(self,key)
            local rt=shared.runtime
            if rt and rt.live and rt.settings.SilentEnabled and not caller() and
                (key=="Hit" or key=="Target") and typeof(self)=="Instance" and self:IsA("Mouse") then
                local t=chosenSilentPart()
                if t then
                    if key=="Hit" then return CFrame.new(t.point) end
                    if key=="Target" then return t.part end
                end
            end
            return oldIndex(self,key)
        end))
    end)
    shared.indexInstalled=okIndex
    shared.installed=okNamecall or okIndex
    S.hookStatus=shared.installed and "Installed (game compatibility unverified)" or "Hook failed"
    silentStatus.Text=S.hookStatus
    setStatus(S.hookStatus,shared.installed)
    return shared.installed
end
S.installHooks=installHooks
if C.SilentEnabled then installHooks() end

-- ============================================================
-- PLAYER ESP: Highlights + Billboard + optional screen tracers
-- ============================================================
local function clearEsp(player)
    local entry=S.esp[player]
    if not entry then return end
    for _,key in ipairs({"highlight","bill","tracer"}) do
        local obj=entry[key]
        if obj and typeof(obj)=="Instance" then pcall(function() obj:Destroy() end) end
    end
    S.esp[player]=nil
end
local function ensureEsp(player)
    local ch=player.Character
    if not ch then return nil end
    local old=S.esp[player]
    if old and old.char==ch then return old end
    if old then clearEsp(player) end
    local head=ch:FindFirstChild("Head") or ch:FindFirstChild("HumanoidRootPart")
    if not head then return nil end
    local highlight=create("Highlight",{Name="KiciaVisual",Adornee=ch,Enabled=false,
        DepthMode=Enum.HighlightDepthMode.AlwaysOnTop,FillColor=COLOR.accent,
        FillTransparency=.77,OutlineColor=COLOR.accent2,OutlineTransparency=.08},ch)
    local bill=create("BillboardGui",{Name="KiciaESP",Adornee=head,
        Size=UDim2.fromOffset(200,50),AlwaysOnTop=true,
        StudsOffsetWorldSpace=Vector3.new(0,2.15,0),Enabled=false},GUI)
    local name=txt(bill,player.DisplayName,12,COLOR.accent2,true,
        {Size=UDim2.new(1,0,0,22),TextXAlignment=Enum.TextXAlignment.Center,
            TextStrokeTransparency=.35})
    local dist=txt(bill,"",10,COLOR.text,true,
        {Position=UDim2.fromOffset(0,21),Size=UDim2.new(1,0,0,20),
            TextXAlignment=Enum.TextXAlignment.Center,TextStrokeTransparency=.35})
    local tracer=create("Frame",{Name="KiciaTracer",BackgroundColor3=COLOR.accent,
        BorderSizePixel=0,Visible=false,ZIndex=2},GUI)
    old={char=ch,highlight=highlight,bill=bill,name=name,dist=dist,tracer=tracer}
    S.esp[player]=old
    return old
end
local function updateEsp(cam)
    if not (C.PlayerESP or C.ESPTracers or C.ESPChams) then
        for p in pairs(S.esp) do clearEsp(p) end
        return
    end
    for p in pairs(S.esp) do
        if not isOpponent(p,C.ESPTeamCheck) then clearEsp(p) end
    end
    local v=cam.ViewportSize
    for _,p in ipairs(Players:GetPlayers()) do
        if isOpponent(p,C.ESPTeamCheck) then
            local e=ensureEsp(p)
            if e then
                e.highlight.Enabled=C.ESPChams
                e.bill.Enabled=C.PlayerESP and (C.ESPNames or C.ESPDistance)
                e.name.Visible=C.ESPNames
                e.dist.Visible=C.ESPDistance
                local root=e.char:FindFirstChild("HumanoidRootPart") or e.char:FindFirstChild("Head")
                if root then
                    local d=(root.Position-cam.CFrame.Position).Magnitude
                    e.dist.Text=string.format("%d studs",math.floor(d+.5))
                    local loc,onscreen=cam:WorldToViewportPoint(root.Position)
                    e.tracer.Visible=C.ESPTracers and onscreen and loc.Z>0
                    if e.tracer.Visible then
                        local a=Vector2.new(v.X*.5,v.Y-8)
                        local b=Vector2.new(loc.X,loc.Y)
                        local delta=b-a
                        e.tracer.Size=UDim2.fromOffset(delta.Magnitude,1.5)
                        e.tracer.Position=UDim2.fromOffset((a.X+b.X)*.5,(a.Y+b.Y)*.5)
                        e.tracer.Rotation=math.deg(math.atan2(delta.Y,delta.X))
                    end
                else
                    e.tracer.Visible=false
                end
            end
        end
    end
end
connect(Players.PlayerRemoving,clearEsp)

local fovCircle=create("Frame",{Name="KiciaAimFov",AnchorPoint=Vector2.new(.5,.5),
    BackgroundTransparency=1,BorderSizePixel=0,Visible=false,ZIndex=1},GUI)
corner(fovCircle,1000);stroke(fovCircle,COLOR.accent,1.2,.2)
local targetDot=create("Frame",{Name="KiciaTargetDot",AnchorPoint=Vector2.new(.5,.5),
    Size=UDim2.fromOffset(5,5),BackgroundColor3=COLOR.accent,
    Visible=false,ZIndex=3,BorderSizePixel=0},GUI)
corner(targetDot,6)

-- ============================================================
-- PLAYER / CAMERA / WORLD RESTORABLE OVERRIDES
-- ============================================================
local lightIsSet=false
local customFOVWasSet=false
local function applyLighting()
    if C.Fullbright then
        if not lightIsSet then
            for k in pairs(S.lightBackup) do S.lightBackup[k]=Lighting[k] end
        end
        lightIsSet=true
        Lighting.Ambient=Color3.new(1,1,1)
        Lighting.OutdoorAmbient=Color3.new(1,1,1)
        Lighting.Brightness=3
        Lighting.ClockTime=14
    elseif lightIsSet then
        lightIsSet=false
        for k,v in pairs(S.lightBackup) do Lighting[k]=v end
    end
end
local function applyCamera(cam)
    if C.CameraFOVEnabled then
        if not customFOVWasSet then S.origFov=cam.FieldOfView end
        customFOVWasSet=true
        cam.FieldOfView=C.CameraFOV
    elseif customFOVWasSet then
        customFOVWasSet=false
        if S.origFov then cam.FieldOfView=S.origFov end
    end
end
local function applyMovement()
    local ch=LP.Character
    local hum=ch and ch:FindFirstChildOfClass("Humanoid")
    if hum and S.activeHum~=hum then
        S.activeHum=hum;S.origWalk=hum.WalkSpeed;S.origJump=hum.JumpPower
    end
    if hum then
        if C.WalkSpeedEnabled then
            hum.WalkSpeed=C.WalkSpeed
        elseif S.origWalk and hum.WalkSpeed==C.WalkSpeed then
            hum.WalkSpeed=S.origWalk
        end
        if C.JumpPowerEnabled then
            hum.UseJumpPower=true;hum.JumpPower=C.JumpPower
        elseif S.origJump and hum.JumpPower==C.JumpPower then
            hum.JumpPower=S.origJump
        end
    end
    if ch then
        for _,part in ipairs(ch:GetDescendants()) do
            if part:IsA("BasePart") then
                if C.Noclip then
                    if S.oldCollisions[part]==nil then S.oldCollisions[part]=part.CanCollide end
                    part.CanCollide=false
                elseif S.oldCollisions[part]~=nil then
                    part.CanCollide=S.oldCollisions[part]
                    S.oldCollisions[part]=nil
                end
            end
        end
    end
end

-- ============================================================
-- COMBAT: track, respect reaction/switch delays, aim, trigger, rage
-- ============================================================
local function aimCamera(cam,point,dt,rage)
    local origin=cam.CFrame.Position
    local d=point-origin
    if d.Magnitude<=.01 then return end
    local desired=CFrame.lookAt(origin,point)
    local alpha
    if rage or C.AimbotType=="Snap" then
        alpha=1
    elseif C.AimbotType=="Spring" then
        alpha=1-math.exp(-dt* C.Speed*3*C.Strength/(1+C.Smoothing*.22))
    else
        alpha=math.clamp(dt*C.Speed*4*C.Strength/(1+C.Smoothing*.26),.005,1)
    end
    cam.CFrame=cam.CFrame:Lerp(desired,alpha)
end
local function canAim()
    if not weaponMatches() then return false end
    if C.DisableOnReload and reloading() then return false end
    if C.OnlyOnScope and not isScoped() then return false end
    return true
end
local function setTarget(selected)
    local pl=selected and selected.player or nil
    if pl~=S.lastTarget then
        S.lastTarget=pl
        S.targetSince=os.clock()
        S.readyAt=os.clock()+C.SwitchDelay+C.ReactionTime
    end
    S.aimTarget=selected
    S.targetPart=selected and selected.part or nil
    runtime.target=selected
end
local function frameUpdate(dt)
    if not S.live then return end
    local cam=camNow()
    if not cam then return end
    updateScale()
    local center=getCenter(cam)
    fovCircle.Visible=C.ShowFOV
    fovCircle.Position=UDim2.fromOffset(center.X,center.Y)
    fovCircle.Size=UDim2.fromOffset(C.TargetFOV*2,C.TargetFOV*2)

    local active=C.Enabled or C.SilentEnabled or C.TriggerEnabled or C.RageEnabled
    local tar=nil
    if active and canAim() then
        tar=chooseTarget(cam,C.RageEnabled and C.RageFOV or C.TargetFOV,
            (C.TriggerEnabled and C.TriggerRequireVisible) or (C.SilentEnabled and C.TriggerRequireVisible))
    end
    setTarget(tar)
    targetDot.Visible=false
    if tar then
        local screen,onscreen=cam:WorldToViewportPoint(tar.point)
        targetDot.Visible=(onscreen and screen.Z>0)
        targetDot.Position=UDim2.fromOffset(screen.X,screen.Y)
    end
    if tar and os.clock()>=S.readyAt then
        local aimDown=(not C.AimHold) or S.aimHeld or UIS.TouchEnabled
        if (C.Enabled and aimDown) or C.RageEnabled then
            aimCamera(cam,tar.point,dt,C.RageEnabled)
        end
        local now=os.clock()
        if C.RageEnabled and now-S.lastRage>=C.RageFireDelay then
            S.lastRage=now;emitFire()
        elseif C.TriggerEnabled and now-S.lastTrigger>=C.TriggerDelay then
            local pos=cam:WorldToViewportPoint(tar.point)
            local delta=(Vector2.new(pos.X,pos.Y)-center).Magnitude
            if delta<=C.TriggerRadius and
                (not C.TriggerRequireVisible or clearRay(cam.CFrame.Position,tar.part.Position,tar.char)) then
                S.lastTrigger=now;emitFire()
            end
        end
    end
    applyLighting()
    applyCamera(cam)
    if os.clock()-S.lastEsp>=.16 then
        S.lastEsp=os.clock()
        updateEsp(cam)
    end
end
RunService:BindToRenderStep(S.renderName,Enum.RenderPriority.Camera.Value+2,frameUpdate)
connect(RunService.Stepped,function()
    if S.live and (C.WalkSpeedEnabled or C.JumpPowerEnabled or C.Noclip or S.activeHum) then
        applyMovement()
    end
end)
connect(UIS.InputBegan,function(input,processed)
    if input.UserInputType==Enum.UserInputType.MouseButton2 then S.aimHeld=true end
    if input.KeyCode==Enum.KeyCode.RightShift and not processed then minimized(not S.minimized) end
end)
connect(UIS.InputEnded,function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton2 then S.aimHeld=false end
end)
connect(LP.Idled,function()
    if not S.live or not C.AntiAFK then return end
    pcall(function()
        local vu=game:GetService("VirtualUser")
        vu:CaptureController();vu:ClickButton2(Vector2.new(0,0))
    end)
end)

-- Clean shutdown: no orphan loops, GUI, ESP or local movement changes.
local function unload()
    if not S.live then return end
    S.live=false
    runtime.live=false
    if shared.runtime==runtime then shared.runtime=nil end
    clearMenu()
    pcall(function() RunService:UnbindFromRenderStep(S.renderName) end)
    for _,conn in ipairs(S.connections) do pcall(function() conn:Disconnect() end) end
    for p in pairs(S.esp) do clearEsp(p) end
    for part,was in pairs(S.oldCollisions) do
        pcall(function() part.CanCollide=was end)
    end
    if S.activeHum and S.activeHum.Parent then
        pcall(function()
            if S.origWalk then S.activeHum.WalkSpeed=S.origWalk end
            if S.origJump then S.activeHum.JumpPower=S.origJump end
        end)
    end
    for k,v in pairs(S.lightBackup) do pcall(function() Lighting[k]=v end) end
    if customFOVWasSet and S.origFov then
        pcall(function() local cam=camNow();if cam then cam.FieldOfView=S.origFov end end)
    end
    pcall(function() GUI:Destroy() end)
    if type(ENV.KiciaHooker)=="table" and ENV.KiciaHooker.Unload==unload then
        ENV.KiciaHooker=nil
    end
end
S.unload=unload
ENV.KiciaHooker={Unload=unload,Config=C,Version="2.0",Status=function()return S.status end}
detectFire()
silentStatus.Text="Silent hook: "..S.hookStatus
setStatus("KiciaHooker loaded | "..(S.autoFireSupported and "input interface found" or "aim-only input"),true)
