function phoneToE164(value){const digits=String(value).replace(/\D/g,"");if(digits.length===10||digits.length===11)return "+55"+digits;if(digits.startsWith("55")&&(digits.length===12||digits.length===13))return "+"+digits;throw new Error("Informe um telefone brasileiro com DDD.");}
function formatBrazilPhone(value){let digits=String(value).replace(/\D/g,"");if(digits.startsWith("55")&&digits.length>=12)digits=digits.slice(2);digits=digits.slice(0,11);const area=digits.slice(0,2),number=digits.slice(2);if(!digits)return "";if(digits.length<=2)return "("+area;if(digits.length<=6)return "("+area+") "+number;if(digits.length<=10)return "("+area+") "+number.slice(0,4)+"-"+number.slice(4);return "("+area+") "+number.slice(0,5)+"-"+number.slice(5)}
function setupPhoneMask(input){if(!input)return;input.type="tel";input.inputMode="numeric";input.maxLength=15;input.placeholder="(99) 99999-9999";input.value=formatBrazilPhone(input.value);input.addEventListener("input",()=>{input.value=formatBrazilPhone(input.value)});}
const products=[
{name:"GHK-Cu",dose:"50",category:"Peptídeos",description:"Peptídeo apresentado em frasco com 50 mg de material em pó liofilizado. Esta ficha demonstra como a plataforma exibirá a identificação, a apresentação e as informações de cada item.",price:"R$ 189,00",badge:"EM DESTAQUE"},
{name:"KLOW",dose:"80",category:"Peptídeos",description:"Apresentação demonstrativa KLOW com 80 mg em pó liofilizado. A descrição, os dados técnicos e os documentos específicos poderão ser cadastrados e revisados pela administração do grupo.",price:"R$ 329,00",badge:"NOVO"},
{name:"Retatrutide",dose:"10",category:"Pesquisa",description:"Item de catálogo demonstrativo com apresentação de 10 mg. Esta página não contém instruções de uso ou alegações de eficácia; consulte a documentação técnica correspondente ao lote.",price:"R$ 259,00",badge:"POPULAR"},
{name:"Tirzepatide",dose:"10",category:"Pesquisa",description:"Produto demonstrativo com apresentação de 10 mg em pó liofilizado. As informações completas do produto e os documentos aplicáveis serão disponibilizados na ficha oficial.",price:"R$ 219,00",badge:""},
{name:"BPC-157",dose:"5",category:"Peptídeos",description:"Exemplo de produto para demonstrar a ficha individual do catálogo, com identificação da apresentação e espaço para informações técnicas verificadas.",price:"R$ 149,00",badge:""},
{name:"TB-500",dose:"5",category:"Peptídeos",description:"Item ilustrativo de 5 mg para demonstrar a navegação entre produtos. A descrição final deverá ser preenchida com dados técnicos e documentação confirmados.",price:"R$ 169,00",badge:""}
];
let activeCategory="Todos";
const grid=document.querySelector("#product-grid");
const search=document.querySelector("#product-search");
const productModal=document.querySelector("#product-modal");
const authModal=document.querySelector("#auth-modal");
const authForm=document.querySelector("#auth-form");
setupPhoneMask(authForm.elements.phone);
let selectedProduct=null;
function renderProducts(){
 const q=search.value.trim().toLowerCase();
 const visible=products.filter(p=>(activeCategory==="Todos"||p.category===activeCategory)&&(p.name.toLowerCase().includes(q)||p.description.toLowerCase().includes(q)));
 document.querySelector("#results-count").textContent=visible.length.toString().padStart(2,"0")+" produtos";
 grid.innerHTML=visible.length?visible.map(p=>'<article class="product-card" tabindex="0" role="button" aria-label="Ver detalhes de '+p.name+'" data-product="'+p.name+'"><div class="product-visual">'+(p.badge?'<span class="product-badge">'+p.badge+'</span>':"")+'<div class="mini-vial"><div class="mini-cap"></div><div class="mini-neck"></div><div class="mini-label"><span class="mini-logo">BIOVIBE</span><span class="mini-sub">PEPTIDES</span><b class="mini-name">'+p.name.toUpperCase()+'</b><strong class="mini-dose">'+p.dose+'<small>MG</small></strong><small class="mini-kind">LYOPHILIZED POWDER</small></div></div></div><div class="product-info"><span class="product-category">'+p.category+'</span><h3>'+p.name+'</h3><p class="product-description">'+p.description+'</p><div class="product-bottom"><div class="product-price"><small>Valor demonstrativo</small><strong>'+p.price+'</strong></div><span class="view-details">Ver detalhes <b>↗</b></span></div></div></article>').join(""):'<div class="empty-state">Nenhum produto encontrado. Tente outra busca.</div>';
 grid.querySelectorAll(".product-card").forEach(card=>{
  const open=()=>showProduct(card.dataset.product);
  card.addEventListener("click",open);
  card.addEventListener("keydown",e=>{if(e.key==="Enter"||e.key===" "){e.preventDefault();open()}});
 });
}
function showProduct(name){
 selectedProduct=products.find(p=>p.name===name);
 if(!selectedProduct)return;
 document.querySelector("#detail-name").textContent=selectedProduct.name;
 document.querySelector("#detail-vial-name").textContent=selectedProduct.name.toUpperCase();
 document.querySelector("#detail-vial-dose").innerHTML=selectedProduct.dose+"<small>MG</small>";
 document.querySelector("#detail-category").textContent=selectedProduct.category;
 document.querySelector("#detail-description").textContent=selectedProduct.description;
 document.querySelector("#detail-dose").textContent=selectedProduct.dose+" mg";
 document.querySelector("#detail-price").textContent=selectedProduct.price;
 productModal.hidden=false;
 document.body.style.overflow="hidden";
 document.querySelector("#product-modal-close").focus();
}
function closeProduct(){productModal.hidden=true;document.body.style.overflow="";}
document.querySelector("#product-modal-close").addEventListener("click",closeProduct);
productModal.addEventListener("click",e=>{if(e.target===productModal)closeProduct()});
document.querySelector("#detail-interest").addEventListener("click",()=>{const name=selectedProduct?.name||"este produto";closeProduct();openAuth("register","Crie seu acesso para demonstrar interesse em "+name+".")});
document.querySelectorAll(".filter-chip").forEach(btn=>btn.addEventListener("click",()=>{document.querySelectorAll(".filter-chip").forEach(b=>b.classList.remove("active"));btn.classList.add("active");activeCategory=btn.dataset.category;renderProducts()}));
search.addEventListener("input",renderProducts);
renderProducts();
let authMode="login";
function openAuth(mode,message=""){
 authMode=mode;
 const register=mode==="register";
 document.querySelector("#auth-title").textContent=register?"Crie sua conta":"Acesse sua conta";
 document.querySelector("#auth-description").textContent=register?"Cadastre-se para participar dos grupos Biovibe.":"Entre para acompanhar seus grupos e seleções.";
 authForm.elements.name.hidden=!register;
 authForm.elements.name.required=register;
 authForm.elements.password.autocomplete=register?"new-password":"current-password";
 document.querySelector("#auth-submit").innerHTML=(register?"Criar conta":"Entrar")+' <span>→</span>';
 document.querySelector("#auth-switch").innerHTML=register?'Já tem uma conta? <button type="button" data-switch="login">Entrar</button>':'Ainda não tem conta? <button type="button" data-switch="register">Criar conta</button>';
 document.querySelector("#demo-message").textContent=message;
 authModal.hidden=false;
 document.body.style.overflow="hidden";
}
function closeAuth(){authModal.hidden=true;document.body.style.overflow="";}
function goToParticipantArea(){window.location.assign(new URL("./cliente.html",document.baseURI).href)}document.querySelectorAll("[data-open-auth]").forEach(el=>el.addEventListener("click",e=>{e.preventDefault();openAuth(el.dataset.openAuth)}));
document.querySelector("#auth-modal .modal-close").addEventListener("click",closeAuth);
authModal.addEventListener("click",e=>{if(e.target===authModal)closeAuth()});
document.addEventListener("keydown",e=>{if(e.key==="Escape"){if(!productModal.hidden)closeProduct();else if(!authModal.hidden)closeAuth()}});
document.querySelector("#auth-switch").addEventListener("click",e=>{if(e.target.dataset.switch)openAuth(e.target.dataset.switch)});
authForm.addEventListener("submit",async e=>{e.preventDefault();const feedback=document.querySelector("#demo-message"),submit=document.querySelector("#auth-submit");submit.disabled=true;feedback.textContent="";try{const phone=phoneToE164(authForm.elements.phone.value),password=authForm.elements.password.value;if(authMode==="login"){const {error}=await window.supabaseClient.auth.signInWithPassword({phone,password});if(error)throw error;feedback.textContent="Login realizado. Abrindo sua área...";goToParticipantArea();return;}const fullName=authForm.elements.name.value.trim();if(fullName.length<3)throw new Error("Informe seu nome completo.");const {data,error}=await window.supabaseClient.auth.signUp({phone,password,options:{data:{full_name:fullName}}});if(error)throw error;if(!data.session){feedback.textContent="Cadastro criado, mas o Supabase não iniciou a sessão. Confira se a confirmação de telefone está desativada no provedor Phone.";return;}feedback.textContent="Conta criada com sucesso. Abrindo sua área...";goToParticipantArea();}catch(error){feedback.textContent=authErrorMessage(error);}finally{submit.disabled=false;}});
function authErrorMessage(error){const message=String(error?.message||"");if(/already registered|already exists/i.test(message))return "Este telefone já possui cadastro. Entre com sua senha.";if(/invalid login credentials/i.test(message))return "Telefone ou senha incorretos.";if(/password should be|at least/i.test(message))return "A senha não atende aos requisitos configurados.";if(/phone/i.test(message)&&/valid|format/i.test(message))return "Não foi possível validar o telefone. Confira o DDD e o número.";return message||"Não foi possível concluir a autenticação. Tente novamente.";}
document.querySelector(".menu-toggle").addEventListener("click",()=>{
 const nav=document.querySelector(".desktop-nav");
 const open=nav.style.display==="flex";
 nav.style.cssText=open?"":"display:flex;position:absolute;z-index:10;top:104px;left:12px;right:12px;padding:20px;background:white;border:1px solid #e4e9f0;border-radius:10px;box-shadow:0 12px 35px #061a3c22;flex-direction:column;gap:18px";
});
