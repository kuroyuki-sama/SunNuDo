Config = {}

-- 왼쪽 위 근무 표시가 뜨는 직업
Config.Jobs = {
    police    = { label = '경찰',         color = '#2f6fe0' },
    ambulance = { label = 'EMS',          color = '#d94040' },
    cityhall  = { label = '시청',         color = '#e9edf0', dark = true },
    traffic   = { label = '교통정비공사', color = '#f1d36b', dark = true },
    reporter  = { label = '방송국',       color = '#f3a35c', dark = true },
}

Config.ShowBadge = true
Config.UseUniforms = true
Config.ChangeAnim = true

-- 교통정비공사는 출근할 때 복장을 선택해요.
Config.ShowStylePickerFor = { traffic = true }
Config.RememberStyle = true

--
-- 중요: 근무복은 qb-clothing과 같은 OutfitData 형식을 사용해요.
-- bnd_duty가 SetPedComponentVariation을 직접 조합하지 않고
-- qb-clothing:client:loadOutfit 이벤트를 그대로 호출합니다.
-- 그래서 경찰/EMS와 기자/교통공사가 같은 적용 경로를 사용해요.
--
-- outfitData의 키 이름은 qb-clothing과 동일해요:
-- pants, arms, t-shirt, vest, torso2, shoes, accessory, bag,
-- decals, mask, hat, glass, ear 등.
--
-- 경찰/EMS 값은 현재 서버의 qb-clothing/config.lua의 기본 직업복을 그대로 복사했습니다.
-- 기자는 현재 서버에 이미 존재하는 realestate "Worker" OutfitData를 기반으로,
-- 교통공사 기본형/택시형도 같은 OutfitData 방식으로 정의했습니다.
--
Config.Uniforms = {
    police = {
        male = {
            label = '경찰 · 기본 근무복',
            outfitData = {
                ['pants'] = { item = 24, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['arms'] = { item = 19, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['t-shirt'] = { item = 58, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['vest'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['torso2'] = { item = 55, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['shoes'] = { item = 51, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['accessory'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['bag'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['hat'] = { item = -1, texture = -1, defaultItem = 0, defaultTexture = 0 },
                ['glass'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['mask'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
            },
        },
        female = {
            label = '경찰 · 기본 근무복',
            outfitData = {
                ['pants'] = { item = 133, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['arms'] = { item = 31, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['t-shirt'] = { item = 35, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['vest'] = { item = 34, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['torso2'] = { item = 48, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['shoes'] = { item = 52, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['accessory'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['bag'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['hat'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['glass'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['mask'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
            },
        },
    },

    ambulance = {
        male = {
            label = 'EMS · 기본 근무복',
            outfitData = {
                ['arms'] = { item = 85, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['t-shirt'] = { item = 129, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['torso2'] = { item = 250, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['vest'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['decals'] = { item = 58, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['accessory'] = { item = 127, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['bag'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['pants'] = { item = 96, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['shoes'] = { item = 54, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['mask'] = { item = 121, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['hat'] = { item = 122, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['glass'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['ear'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
            },
        },
        female = {
            label = 'EMS · 기본 근무복',
            outfitData = {
                ['arms'] = { item = 109, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['t-shirt'] = { item = 159, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['torso2'] = { item = 258, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['vest'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['decals'] = { item = 66, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['accessory'] = { item = 97, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['bag'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['pants'] = { item = 99, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['shoes'] = { item = 55, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['mask'] = { item = 121, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['hat'] = { item = 123, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['glass'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['ear'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
            },
        },
    },

    -- 방송국: 현재 qb-clothing의 realestate Worker 프리셋을 기반으로 사용해요.
    reporter = {
        male = {
            label = '방송국 · 기자 정장',
            outfitData = {
                ['pants'] = { item = 28, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['arms'] = { item = 1, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['t-shirt'] = { item = 31, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['vest'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['torso2'] = { item = 294, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['shoes'] = { item = 10, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['accessory'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['bag'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['hat'] = { item = 12, texture = -1, defaultItem = 0, defaultTexture = 0 },
                ['glass'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['mask'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
            },
        },
        female = {
            label = '방송국 · 기자 코트 정장',
            outfitData = {
                ['pants'] = { item = 57, texture = 2, defaultItem = 0, defaultTexture = 0 },
                ['arms'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['t-shirt'] = { item = 34, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['vest'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['torso2'] = { item = 105, texture = 7, defaultItem = 0, defaultTexture = 0 },
                ['shoes'] = { item = 8, texture = 5, defaultItem = 0, defaultTexture = 0 },
                ['accessory'] = { item = 11, texture = 3, defaultItem = 0, defaultTexture = 0 },
                ['bag'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['hat'] = { item = -1, texture = -1, defaultItem = 0, defaultTexture = 0 },
                ['glass'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                ['mask'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
            },
        },
    },

    traffic = {
        male = {
            hi_vis = {
                label = '교통공사 · 현장 근무복',
                outfitData = {
                    -- 기본 경찰 OutfitData와 동일한 적용 경로를 사용해요.
                    -- 실제 형광조끼가 들어오는 슬롯은 서버 의상 구성에 따라 달라질 수 있어요.
                    ['pants'] = { item = 24, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['arms'] = { item = 19, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['t-shirt'] = { item = 58, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['vest'] = { item = 7, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['torso2'] = { item = 59, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['shoes'] = { item = 51, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['accessory'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['bag'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['hat'] = { item = -1, texture = -1, defaultItem = 0, defaultTexture = 0 },
                    ['glass'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['mask'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                },
            },
            taxi = {
                label = '교통공사 · 택시기사',
                outfitData = {
                    ['pants'] = { item = 28, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['arms'] = { item = 1, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['t-shirt'] = { item = 31, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['vest'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['torso2'] = { item = 294, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['shoes'] = { item = 10, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['accessory'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['bag'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['hat'] = { item = -1, texture = -1, defaultItem = 0, defaultTexture = 0 },
                    ['glass'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['mask'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                },
            },
        },
        female = {
            hi_vis = {
                label = '교통공사 · 현장 근무복',
                outfitData = {
                    ['pants'] = { item = 57, texture = 2, defaultItem = 0, defaultTexture = 0 },
                    ['arms'] = { item = 31, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['t-shirt'] = { item = 34, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['vest'] = { item = 7, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['torso2'] = { item = 105, texture = 7, defaultItem = 0, defaultTexture = 0 },
                    ['shoes'] = { item = 8, texture = 5, defaultItem = 0, defaultTexture = 0 },
                    ['accessory'] = { item = 11, texture = 3, defaultItem = 0, defaultTexture = 0 },
                    ['bag'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['hat'] = { item = -1, texture = -1, defaultItem = 0, defaultTexture = 0 },
                    ['glass'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['mask'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                },
            },
            taxi = {
                label = '교통공사 · 택시기사',
                outfitData = {
                    ['pants'] = { item = 57, texture = 2, defaultItem = 0, defaultTexture = 0 },
                    ['arms'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['t-shirt'] = { item = 34, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['vest'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['torso2'] = { item = 105, texture = 7, defaultItem = 0, defaultTexture = 0 },
                    ['shoes'] = { item = 8, texture = 5, defaultItem = 0, defaultTexture = 0 },
                    ['accessory'] = { item = 11, texture = 3, defaultItem = 0, defaultTexture = 0 },
                    ['bag'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['hat'] = { item = -1, texture = -1, defaultItem = 0, defaultTexture = 0 },
                    ['glass'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                    ['mask'] = { item = 0, texture = 0, defaultItem = 0, defaultTexture = 0 },
                },
            },
        },
    },
}

Config.UniformChoiceOrder = { 'hi_vis', 'taxi' }
Config.UniformChoiceLabels = {
    hi_vis = '형광조끼 근무복',
    taxi = '택시기사 근무복',
}
